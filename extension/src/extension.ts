import * as path from 'path';
import * as vscode from 'vscode';
import { openPrefilledSession } from './claude';
import { issueUrl, planProgress, type Plan } from './model';
import { PipelineTreeProvider } from './tree/provider';
import type { Node } from './tree/nodes';
import { watchPipeline } from './watch';

export async function activate(context: vscode.ExtensionContext): Promise<void> {
  const provider = new PipelineTreeProvider();
  const view = vscode.window.createTreeView<Node>('drupalPipeline.tree', {
    treeDataProvider: provider,
    showCollapseAll: true,
  });
  const status = vscode.window.createStatusBarItem(vscode.StatusBarAlignment.Left, 100);
  status.command = 'drupalPipeline.revealInProgress';
  context.subscriptions.push(provider, view, status);

  const refreshStatusBar = () => {
    const running = provider.runningPlans();
    if (running.length === 0) {
      status.hide();
      return;
    }
    const [first] = running;
    const progress = planProgress(first.plan);
    status.text = `$(sync~spin) ${first.plan.name} ${progress.complete}/${progress.total}`;
    status.tooltip =
      running.length === 1
        ? `${first.plan.name} is running — ${progress.complete} of ${progress.total} tickets complete.`
        : `${running.length} plans in flight. /drupal-run refuses to start while another is in progress.`;
    status.show();
  };

  const refreshAll = async () => {
    await provider.refresh();
    refreshStatusBar();
  };

  context.subscriptions.push(
    watchPipeline(async (changes) => {
      for (const change of changes) {
        // A change inside one plan redraws that plan's node; anything else redraws the tree.
        const handled = change.plan
          ? await provider.refreshPlan(change.root, change.plan)
          : false;
        if (!handled) await provider.refresh();
      }
      refreshStatusBar();
    }),
    vscode.workspace.onDidChangeWorkspaceFolders(refreshAll),
    vscode.workspace.onDidChangeConfiguration((event) => {
      if (event.affectsConfiguration('drupalPipeline')) void refreshAll();
    }),
  );

  context.subscriptions.push(
    vscode.commands.registerCommand('drupalPipeline.refresh', refreshAll),

    vscode.commands.registerCommand(
      'drupalPipeline.open',
      async (file: string, line?: number) => {
        const document = await vscode.workspace.openTextDocument(vscode.Uri.file(file));
        const editor = await vscode.window.showTextDocument(document, { preview: true });
        if (line !== undefined) {
          const position = new vscode.Position(line, 0);
          editor.selection = new vscode.Selection(position, position);
          editor.revealRange(
            new vscode.Range(position, position),
            vscode.TextEditorRevealType.InCenter,
          );
        }
      },
    ),

    vscode.commands.registerCommand('drupalPipeline.runPlan', async (node: Node) => {
      if (node?.kind !== 'plan') return;
      await openPrefilledSession(`/drupal-run ${node.plan.name}`);
    }),

    vscode.commands.registerCommand('drupalPipeline.ticketPlan', async (node: Node) => {
      if (node?.kind !== 'plan') return;
      await openPrefilledSession(`/drupal-tickets ${node.plan.name}`);
    }),

    vscode.commands.registerCommand('drupalPipeline.diagnoseTicket', async (node: Node) => {
      if (node?.kind !== 'ticket') return;
      const { plan, ticket } = node;
      const file = ticket.file
        ? vscode.workspace.asRelativePath(ticket.file)
        : `${vscode.workspace.asRelativePath(plan.dir)}/tickets/`;
      await openPrefilledSession(
        `Ticket ${String(ticket.number).padStart(2, '0')} of the ${plan.name} plan failed. ` +
          `Read ${file} — its Run notes carry the gate output — and diagnose why. ` +
          `Do not start a run or change any Status line.`,
      );
    }),

    vscode.commands.registerCommand('drupalPipeline.specCandidate', async (node: Node) => {
      if (node?.kind !== 'candidate') return;
      const { backlog, candidate } = node;

      // A candidate that already produced a plan is the one case worth a question: re-speccing
      // it interviews from scratch and writes a second plan for the same work. Offered rather
      // than blocked — re-speccing an abandoned plan is legitimate.
      if (candidate.status?.kind === 'planned' && candidate.planLink) {
        const spec = 'Spec it again';
        const goto = 'Go to the plan';
        const choice = await vscode.window.showWarningMessage(
          `Candidate #${candidate.ordinal} is already planned as ${candidate.planLink}.`,
          { modal: true, detail: 'Speccing it again interviews from scratch and writes a second plan for the same candidate.' },
          goto,
          spec,
        );
        if (choice === goto) {
          await vscode.commands.executeCommand('drupalPipeline.gotoPlan', node);
          return;
        }
        if (choice !== spec) return;
      }

      await openPrefilledSession(`/drupal-spec ${backlog.module} ${candidate.ordinal}`);
    }),

    vscode.commands.registerCommand('drupalPipeline.improve', async (node?: Node) => {
      const module =
        node?.kind === 'backlog'
          ? node.backlog.module
          : await vscode.window.showInputBox({
              prompt: 'Which module should /drupal-improve scan?',
              placeHolder: 'neo_build',
            });
      if (!module) return;
      await openPrefilledSession(`/drupal-improve ${module}`);
    }),

    vscode.commands.registerCommand('drupalPipeline.spec', async () => {
      await openPrefilledSession('/drupal-spec ');
    }),

    vscode.commands.registerCommand('drupalPipeline.gotoPlan', async (node: Node) => {
      if (node?.kind !== 'candidate') return;
      const planName = node.candidate.planLink;
      if (!planName) return;
      const target = provider.findPlanNode(planName);
      if (target) {
        await view.reveal(target, { select: true, focus: true, expand: true });
        return;
      }
      const choice = await vscode.window.showWarningMessage(
        `Candidate #${node.candidate.ordinal} points at docs/plans/${planName}/, which is not in this workspace.`,
        'Open the backlog',
      );
      if (choice) {
        await vscode.commands.executeCommand(
          'drupalPipeline.open',
          node.backlog.file,
          node.candidate.line,
        );
      }
    }),

    vscode.commands.registerCommand('drupalPipeline.openIssue', async (node: Node) => {
      // The issue is the one record that outlives a site's uncommitted docs/. This only opens
      // it in a browser — nothing is posted, and nothing is read back.
      const issue =
        node?.kind === 'candidate'
          ? node.candidate.issue
          : node?.kind === 'plan'
            ? node.plan.issue
            : undefined;
      if (!issue) return;
      await vscode.env.openExternal(vscode.Uri.parse(issueUrl(issue)));
    }),

    vscode.commands.registerCommand('drupalPipeline.revealInProgress', async () => {
      const running = provider.runningPlans();
      if (running.length === 0) return;
      const target =
        running.length === 1
          ? running[0].plan
          : await pickPlan(running.map((r) => r.plan));
      if (!target) return;
      const node = provider.findPlanNode(target.name);
      if (node) await view.reveal(node, { select: true, focus: true, expand: true });
    }),
  );

  await refreshAll();
}

async function pickPlan(plans: Plan[]): Promise<Plan | undefined> {
  const picked = await vscode.window.showQuickPick(
    plans.map((plan) => ({
      label: plan.name,
      description: path.basename(path.dirname(path.dirname(plan.dir))),
      plan,
    })),
    { title: 'Plans in flight' },
  );
  return picked?.plan;
}

export function deactivate(): void {
  // Nothing to tear down beyond the disposables registered above.
}
