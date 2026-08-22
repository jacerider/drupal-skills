import * as path from 'path';
import * as vscode from 'vscode';
import { IMPROVEMENTS_DIR, PLANS_DIR } from './scan';

/**
 * A run rewrites several files in quick succession — the ticket's status, its checked
 * criteria, then the plan table — so changes are coalesced before anything re-reads the disk.
 */
const DEBOUNCE_MS = 150;

export interface PipelineChange {
  /** Workspace folder the change happened in. */
  root: string;
  /** Plan directory name, when the change was inside one. */
  plan?: string;
}

/**
 * Watch the pipeline's files.
 *
 * These are deliberately left uncommitted in site repos, so this watches the filesystem and
 * never consults git — an untracked plan is the normal case, not an edge case.
 */
export function watchPipeline(
  onChange: (changes: PipelineChange[]) => void,
): vscode.Disposable {
  const watchers: vscode.FileSystemWatcher[] = [];
  const pending = new Map<string, PipelineChange>();
  let timer: NodeJS.Timeout | undefined;

  const flush = () => {
    timer = undefined;
    const changes = [...pending.values()];
    pending.clear();
    if (changes.length > 0) onChange(changes);
  };

  const queue = (uri: vscode.Uri) => {
    const folder = vscode.workspace.getWorkspaceFolder(uri);
    if (!folder) return;
    const root = folder.uri.fsPath;
    const change: PipelineChange = { root, plan: planNameFor(root, uri.fsPath) };
    pending.set(`${change.root}::${change.plan ?? ''}`, change);
    if (timer) clearTimeout(timer);
    timer = setTimeout(flush, DEBOUNCE_MS);
  };

  for (const folder of vscode.workspace.workspaceFolders ?? []) {
    for (const glob of [
      `${PLANS_DIR}/*/plan.md`,
      `${PLANS_DIR}/*/spec.md`,
      `${PLANS_DIR}/*/tickets/*.md`,
      `${IMPROVEMENTS_DIR}/*.md`,
    ]) {
      const watcher = vscode.workspace.createFileSystemWatcher(
        new vscode.RelativePattern(folder, glob.split(path.sep).join('/')),
      );
      watcher.onDidChange(queue);
      watcher.onDidCreate(queue);
      watcher.onDidDelete(queue);
      watchers.push(watcher);
    }
  }

  return new vscode.Disposable(() => {
    if (timer) clearTimeout(timer);
    for (const watcher of watchers) watcher.dispose();
  });
}

/** `<root>/docs/plans/<name>/…` → `<name>`, or undefined for a backlog file. */
function planNameFor(root: string, file: string): string | undefined {
  const plansRoot = path.join(root, PLANS_DIR) + path.sep;
  if (!file.startsWith(plansRoot)) return undefined;
  const [name] = file.slice(plansRoot.length).split(path.sep);
  return name || undefined;
}
