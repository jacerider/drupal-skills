import * as vscode from 'vscode';

const CLAUDE_EXTENSION = 'Anthropic.claude-code';

/**
 * Open a new Claude Code session with the prompt already in the input box.
 *
 * `claude-vscode.editor.open(sessionId, prompt, viewColumn)` prefills and stops — the webview
 * calls `setInputText` and waits for the user to press Enter. Nothing here can start a run on
 * its own, which is the point: `/drupal-run` takes a DDEV snapshot, branches every target
 * repository and commits, and a misclick must not be able to begin that.
 *
 * The session id must be `undefined`. Passing one that is already open makes the extension
 * refuse the prefill with "Session is already open. Your prompt was not applied."
 */
export async function openPrefilledSession(prompt: string): Promise<void> {
  const claude = vscode.extensions.getExtension(CLAUDE_EXTENSION);
  if (!claude) {
    await offerClipboard(prompt, 'The Claude Code extension is not installed.');
    return;
  }
  if (!vscode.workspace.isTrusted) {
    // Claude Code declares `untrustedWorkspaces.supported: false`, so it will not activate.
    await offerClipboard(prompt, 'Claude Code does not run in an untrusted workspace.');
    return;
  }

  try {
    await vscode.commands.executeCommand(
      'claude-vscode.editor.open',
      undefined,
      prompt,
      vscode.ViewColumn.Beside,
    );
  } catch (error) {
    await offerClipboard(
      prompt,
      `Could not open a Claude session: ${error instanceof Error ? error.message : String(error)}`,
    );
  }
}

async function offerClipboard(prompt: string, reason: string): Promise<void> {
  const copy = 'Copy prompt';
  const choice = await vscode.window.showWarningMessage(`${reason}`, { detail: prompt }, copy);
  if (choice === copy) {
    await vscode.env.clipboard.writeText(prompt);
    vscode.window.setStatusBarMessage('Prompt copied to the clipboard.', 3000);
  }
}
