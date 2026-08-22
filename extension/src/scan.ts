import * as fs from 'fs/promises';
import * as path from 'path';
import type { Backlog, Plan, Workspace } from './model';
import { parseBacklog } from './parse/backlog';
import { parsePlan } from './parse/plan';

export const PLANS_DIR = path.join('docs', 'plans');
export const IMPROVEMENTS_DIR = path.join('docs', 'improvements');

/**
 * Read every plan and backlog under one workspace folder.
 *
 * These files are deliberately left uncommitted in site repos — the authoring skills write
 * them and the pipeline never counts them as dirt — so discovery is by filesystem only.
 * Consulting git here would hide the normal case.
 */
export async function scanWorkspace(root: string): Promise<Workspace> {
  const [plans, backlogs] = await Promise.all([scanPlans(root), scanBacklogs(root)]);
  return { root, plans, backlogs };
}

export async function scanPlans(root: string): Promise<Plan[]> {
  const plansRoot = path.join(root, PLANS_DIR);
  const entries = await readDir(plansRoot);
  const dirs = entries.filter((e) => e.isDirectory()).map((e) => path.join(plansRoot, e.name));
  const plans = await Promise.all(dirs.map((dir) => scanPlan(dir)));
  return plans
    .filter((p): p is Plan => p !== undefined)
    .sort((a, b) => a.name.localeCompare(b.name));
}

/** Parse one plan directory. Returns undefined when it holds neither a plan nor a spec. */
export async function scanPlan(dir: string): Promise<Plan | undefined> {
  const planFile = path.join(dir, 'plan.md');
  const specFile = path.join(dir, 'spec.md');
  const [planContent, specContent, ticketFiles] = await Promise.all([
    readFile(planFile),
    readFile(specFile),
    readDir(path.join(dir, 'tickets')),
  ]);

  if (planContent === undefined && specContent === undefined) return undefined;

  const ticketPaths = ticketFiles
    .filter((e) => e.isFile() && e.name.endsWith('.md'))
    .map((e) => path.join(dir, 'tickets', e.name))
    .sort();
  const tickets = (
    await Promise.all(
      ticketPaths.map(async (file) => {
        const content = await readFile(file);
        return content === undefined ? undefined : { file, content };
      }),
    )
  ).filter((t): t is { file: string; content: string } => t !== undefined);

  return parsePlan({
    dir,
    planFile: planContent === undefined ? undefined : planFile,
    planContent,
    specFile: specContent === undefined ? undefined : specFile,
    specContent,
    tickets,
  });
}

export async function scanBacklogs(root: string): Promise<Backlog[]> {
  const dir = path.join(root, IMPROVEMENTS_DIR);
  const entries = await readDir(dir);
  const files = entries
    .filter((e) => e.isFile() && e.name.endsWith('.md'))
    .map((e) => path.join(dir, e.name))
    .sort();

  const backlogs = await Promise.all(
    files.map(async (file) => {
      const content = await readFile(file);
      return content === undefined ? undefined : parseBacklog(file, content);
    }),
  );
  return backlogs.filter((b): b is Backlog => b !== undefined && b.candidates.length > 0);
}

async function readFile(file: string): Promise<string | undefined> {
  try {
    return await fs.readFile(file, 'utf8');
  } catch {
    return undefined;
  }
}

async function readDir(dir: string) {
  try {
    return await fs.readdir(dir, { withFileTypes: true });
  } catch {
    return [];
  }
}
