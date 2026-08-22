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
  | CandidateNode;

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
}

export interface CandidateNode {
  kind: 'candidate';
  id: string;
  backlog: Backlog;
  candidate: Candidate;
}
