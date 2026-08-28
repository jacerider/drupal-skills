import type { Backlog, Candidate, Plan, Ticket, Workspace } from '../model';
import type { Criterion } from '../parse/meta';

/** Everything the tree can show. `id` is stable across refreshes so expansion survives a run. */
export type Node =
  | WorkspaceNode
  | SectionNode
  | PlanNode
  | TicketNode
  | CriterionNode
  | ProblemsNode
  | ProblemNode
  | BacklogNode
  | CandidateNode
  | GroupNode;

/** A collapsed bucket of finished work, so live rows are not outnumbered by history. */
export interface GroupNode {
  kind: 'group';
  id: string;
  label: string;
  children: Node[];
  /** The node this group sits under, so `reveal` can walk up out of it. */
  parent: Node;
}

export interface WorkspaceNode {
  kind: 'workspace';
  id: string;
  workspace: Workspace;
}

export interface SectionNode {
  kind: 'section';
  id: string;
  section: 'plans' | 'backlog';
  workspace: Workspace;
}

export interface PlanNode {
  kind: 'plan';
  id: string;
  plan: Plan;
}

export interface TicketNode {
  kind: 'ticket';
  id: string;
  plan: Plan;
  ticket: Ticket;
}

export interface CriterionNode {
  kind: 'criterion';
  id: string;
  ticket: Ticket;
  criterion: Criterion;
}

export interface ProblemsNode {
  kind: 'problems';
  id: string;
  plan: Plan;
}

export interface ProblemNode {
  kind: 'problem';
  id: string;
  message: string;
}

export interface BacklogNode {
  kind: 'backlog';
  id: string;
  backlog: Backlog;
  /** This workspace's plans by name, so a candidate's `planned → …` link can be resolved. */
  plans?: Map<string, Plan>;
  /** This workspace's DDEV project name, so a `planned → … on <site>` can be told from an orphan. */
  site?: string;
}

export interface CandidateNode {
  kind: 'candidate';
  id: string;
  backlog: Backlog;
  candidate: Candidate;
  /**
   * The plan its `planned → …` status points at, when that plan is in this workspace. Resolved
   * by the provider, the only place the backlog and the plans are both in scope.
   */
  plan?: Plan;
  /** This workspace's DDEV project name — see `BacklogNode.site`. */
  site?: string;
}
