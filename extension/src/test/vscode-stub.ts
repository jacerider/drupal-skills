/**
 * Enough of the `vscode` API to load the extension outside an extension host.
 *
 * The parser tests cover the format; this covers the wiring — that `activate` registers what
 * package.json declares, that every node builds a real TreeItem, and that the launch actions
 * send the prompts they claim to. Those are the failures `tsc` cannot catch and the ones a
 * user hits first.
 */

/* eslint-disable @typescript-eslint/no-explicit-any */

export interface Recorder {
  commands: Map<string, (...args: any[]) => any>;
  executed: { command: string; args: any[] }[];
  watchers: { pattern: any }[];
  treeView: any;
  statusBar: any;
  warnings: string[];
  /** Overrides for `workspace.getConfiguration('drupalPipeline').get(key, fallback)`. */
  settings: Record<string, any>;
  /** Button label the next `showWarningMessage` returns, or undefined to dismiss. */
  answerWarningWith?: string;
  /** Prompts handed to `claude-vscode.editor.open`. */
  prompts: string[];
  /** URLs handed to `env.openExternal` — the browser is the only thing that ever sees them. */
  external: string[];
  workspaceFolders: { uri: { fsPath: string }; name: string; index: number }[];
  claudeInstalled: boolean;
  isTrusted: boolean;
}

export function createStub(roots: string[]) {
  const recorder: Recorder = {
    commands: new Map(),
    executed: [],
    watchers: [],
    treeView: undefined,
    statusBar: undefined,
    warnings: [],
    settings: {},
    prompts: [],
    external: [],
    workspaceFolders: roots.map((root, index) => ({
      uri: { fsPath: root },
      name: root.split('/').pop() ?? root,
      index,
    })),
    claudeInstalled: true,
    isTrusted: true,
  };

  class EventEmitter<T> {
    private listeners: ((value: T) => void)[] = [];
    event = (listener: (value: T) => void) => {
      this.listeners.push(listener);
      return { dispose: () => undefined };
    };
    fire(value: T) {
      for (const listener of this.listeners) listener(value);
    }
    dispose() {
      this.listeners = [];
    }
  }

  class TreeItem {
    label: any;
    collapsibleState: any;
    id?: string;
    description?: string;
    iconPath?: any;
    contextValue?: string;
    tooltip?: any;
    command?: any;
    constructor(label: any, collapsibleState?: any) {
      this.label = label;
      this.collapsibleState = collapsibleState;
    }
  }

  class ThemeIcon {
    constructor(
      public id: string,
      public color?: any,
    ) {}
  }
  class ThemeColor {
    constructor(public id: string) {}
  }
  class MarkdownString {
    value = '';
    constructor(value?: string) {
      if (value) this.value = value;
    }
    appendMarkdown(text: string) {
      this.value += text;
      return this;
    }
  }
  class Disposable {
    constructor(private readonly callback: () => void) {}
    dispose() {
      this.callback();
    }
  }
  class RelativePattern {
    constructor(
      public base: any,
      public pattern: string,
    ) {}
  }
  class Position {
    constructor(
      public line: number,
      public character: number,
    ) {}
  }
  class Selection {
    constructor(
      public anchor: any,
      public active: any,
    ) {}
  }
  class Range {
    constructor(
      public start: any,
      public end: any,
    ) {}
  }

  const noopEvent = () => ({ dispose: () => undefined });

  const vscode = {
    EventEmitter,
    TreeItem,
    ThemeIcon,
    ThemeColor,
    MarkdownString,
    Disposable,
    RelativePattern,
    Position,
    Selection,
    Range,
    TreeItemCollapsibleState: { None: 0, Collapsed: 1, Expanded: 2 },
    ViewColumn: { Active: -1, Beside: -2 },
    StatusBarAlignment: { Left: 1, Right: 2 },
    TextEditorRevealType: { InCenter: 2 },

    window: {
      createTreeView(_id: string, options: any) {
        recorder.treeView = {
          ...options,
          revealed: [] as any[],
          async reveal(node: any, opts: any) {
            recorder.treeView.revealed.push({ node, opts });
          },
          dispose: () => undefined,
        };
        return recorder.treeView;
      },
      createStatusBarItem() {
        recorder.statusBar = {
          text: '',
          tooltip: '',
          command: '',
          visible: false,
          show() {
            this.visible = true;
          },
          hide() {
            this.visible = false;
          },
          dispose: () => undefined,
        };
        return recorder.statusBar;
      },
      async showWarningMessage(message: string, ...rest: any[]) {
        recorder.warnings.push(message);
        const buttons = rest.filter((r) => typeof r === 'string');
        const answer = recorder.answerWarningWith;
        return answer !== undefined && buttons.includes(answer) ? answer : undefined;
      },
      async showQuickPick(items: any[]) {
        return items[0];
      },
      async showInputBox() {
        return undefined;
      },
      async showTextDocument() {
        return {
          selection: undefined,
          revealRange: () => undefined,
        };
      },
      setStatusBarMessage: () => ({ dispose: () => undefined }),
    },

    workspace: {
      get workspaceFolders() {
        return recorder.workspaceFolders;
      },
      get isTrusted() {
        return recorder.isTrusted;
      },
      getConfiguration() {
        return {
          get: (key: string, fallback: any) =>
            key in recorder.settings ? recorder.settings[key] : fallback,
        };
      },
      createFileSystemWatcher(pattern: any) {
        recorder.watchers.push({ pattern });
        return {
          onDidChange: noopEvent,
          onDidCreate: noopEvent,
          onDidDelete: noopEvent,
          dispose: () => undefined,
        };
      },
      getWorkspaceFolder(uri: any) {
        return recorder.workspaceFolders.find((f) => uri.fsPath.startsWith(f.uri.fsPath));
      },
      onDidChangeWorkspaceFolders: noopEvent,
      onDidChangeConfiguration: noopEvent,
      asRelativePath: (value: any) => String(value?.fsPath ?? value),
      async openTextDocument() {
        return {};
      },
    },

    commands: {
      registerCommand(command: string, callback: (...args: any[]) => any) {
        recorder.commands.set(command, callback);
        return { dispose: () => recorder.commands.delete(command) };
      },
      async executeCommand(command: string, ...args: any[]) {
        recorder.executed.push({ command, args });
        if (command === 'claude-vscode.editor.open') {
          // (sessionId, prompt, viewColumn) — the session id must be undefined or the
          // Claude extension refuses to apply the prompt.
          if (args[0] !== undefined) throw new Error('sessionId must be undefined');
          recorder.prompts.push(String(args[1]));
        }
        const local = recorder.commands.get(command);
        if (local) return local(...args);
        return undefined;
      },
    },

    extensions: {
      getExtension(id: string) {
        return recorder.claudeInstalled && id === 'Anthropic.claude-code' ? {} : undefined;
      },
    },

    Uri: {
      file: (fsPath: string) => ({ fsPath, scheme: 'file' }),
      parse: (value: string) => ({ scheme: value.split(':')[0], toString: () => value }),
    },

    env: {
      clipboard: { writeText: async () => undefined },
      async openExternal(uri: any) {
        recorder.external.push(String(uri));
        return true;
      },
    },
  };

  return { vscode, recorder };
}
