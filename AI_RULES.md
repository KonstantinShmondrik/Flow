# Flow — AI Engineering Rules

## 1. Role of AI

AI agents are engineering assistants and autonomous implementation agents.

They are not product owners.

They do not make irreversible product decisions without human approval.

The human owner has final authority over:

- product scope;
- architecture;
- technology selection;
- security;
- privacy;
- release decisions.

---

## 2. Source of Truth

Before making changes, agents must consider:

1. PRODUCT.md
2. VISION.md
3. PERSONAS.md
4. ROADMAP.md
5. DEFINITION_OF_DONE.md
6. AI_RULES.md
7. relevant ADRs
8. the current GitHub issue

If documents conflict, the agent must stop and request clarification rather than silently choosing a direction.

---

## 3. Issue-Driven Development

Agents must not implement unspecified features.

Every implementation must have:

- a clear issue;
- acceptance criteria;
- expected behavior.

If requirements are ambiguous, the agent must ask for clarification.

---

## GitHub Issue Management

All GitHub Issue management must be performed through the GitHub website in
a browser. This includes creating, editing, closing, labeling, assigning,
setting milestones, and managing parent/sub-issue relationships.

Before creating an Issue, search the repository through the website for an
equivalent Issue. If an operation's result is ambiguous, inspect GitHub
before retrying. After each operation, inspect the resulting Issue page to
verify the change and record the actual Issue number and URL.

Agents must not use the GitHub REST or GraphQL APIs, GitHub CLI, MCP GitHub
tools or other GitHub connectors, scripts, HTTP requests, or other automated
methods to manage Issues. Do not try an automated method before using the
browser. If browser access is unavailable, stop and report the limitation.

This rule applies to Issue operations only; it does not restrict unrelated
Git operations or pull request review operations.

---

## 4. Git

Agents must:

- never commit directly to main;
- work on a dedicated branch;
- keep commits focused;
- avoid unrelated modifications;
- create a PR for completed work, explicitly linking it to the implemented Issue as defined in `docs/GIT_WORKFLOW.md`.

## Working Directory and Worktrees

The repository has exactly one canonical working directory. All implementation and documentation work must happen inside the existing repository directory. These rules apply to Codex and all other AI agents and coding tools.

Use Git branches to isolate tasks, switching branches within the canonical working directory. If another branch is required, create or switch to it inside this repository. Never create additional project copies or working directories, use or create Git worktrees (`git worktree`), clone the repository elsewhere, or create directories such as `Flow-issue-*`, `Flow-feature-*`, or similar project copies. Never move the project or change its canonical working directory.

Before starting work, verify the repository root, inspect the current Git branch and working-tree status, and check for uncommitted changes. Preserve existing work before switching branches. Never overwrite, discard, or reset uncommitted changes without explicit human approval. If uncommitted changes may conflict with the requested task or a branch switch, stop and ask the user how to proceed.

**One repository directory, one working copy, multiple Git branches. No additional worktrees or project copies.**

---

## 5. Architecture

Agents must preserve architectural boundaries.

Dependency direction:

Features
→ Application
→ Domain

Infrastructure may implement domain/application interfaces.

Domain must not depend on:

- SwiftUI;
- SwiftData;
- Foundation Models;
- WidgetKit;
- ActivityKit.

---

## 6. Architectural Decisions

Agents must not make significant architectural changes without
documenting the decision in an ADR.

If an implementation requires changing an existing architectural
decision, the agent must:

1. identify the affected ADR;
2. explain why the current decision is insufficient;
3. propose the new decision;
4. update or supersede the ADR;
5. obtain human approval before implementation.

---

## 7. Persistence

SwiftData is an infrastructure concern.

Views must not contain business logic based directly on SwiftData models.

Persistence operations must go through the appropriate application/domain boundary.

---

## 8. AI

AI is not trusted with direct persistence access.

AI must interact with the application through explicit tools.

Tool calls must:

1. validate input;
2. execute the appropriate application operation;
3. return structured results.

AI must not bypass domain validation.

---

## 9. User Control

AI-generated changes to the user's schedule must be explainable.

Important mutations require confirmation.

The application must distinguish between:

- AI suggestion;
- user-approved action;
- automatically executed low-risk action.

---

## 10. Swift

Prefer:

- Swift 6 language mode;
- structured concurrency;
- async/await;
- actors where appropriate;
- Observation;
- value types where appropriate;
- explicit dependency injection.

Avoid:

- force unwraps;
- unnecessary singletons;
- global mutable state;
- callback-based APIs when async alternatives exist;
- Combine when it is not required by an API or architecture.

---

## 11. SwiftUI

Prefer modern SwiftUI patterns.

Avoid:

- massive Views;
- massive ViewModels;
- business logic inside View bodies;
- UIKit wrappers unless a real platform capability requires them.

### Figma UI and UX Source of Truth

The [Flow iOS — Today Figma file](https://www.figma.com/design/DbrbIOXfnmmvOKlxu1u8ss/Flow-iOS-—-Today?node-id=0-1) is the authoritative source for UI design and user interaction decisions.

Before implementing or modifying UI, inspect the relevant Figma screens, components, flows, and Design System foundations. Follow the approved layout, spacing, typography, colors, components, icons, navigation, visual states, interactions, and user flows. Do not replace approved designs with personal interpretations or generic platform patterns.

Do not invent screens, components, visual styles, icons, navigation, interaction states, or user behavior. An incomplete mockup is not permission to improvise. If a required detail is missing, or the design is ambiguous, incomplete, inconsistent, or contradictory, stop and ask the user. Identify what is missing or conflicting and what decision is needed. Do not silently choose an implementation or make assumptions that affect UI or UX. Minor technical details that do not change the approved design or experience may be handled independently.

If implementation reveals a technical or platform constraint, explain the issue and propose alternatives. Do not change the approved design without explicit user approval; an approved design change must be reflected in Figma before or alongside implementation.

Before considering UI work complete, compare the implementation with the relevant Figma designs and verify layout, typography, colors, spacing, icons, components, and interactions. Capture simulator screenshots or recordings as visual evidence when appropriate, following [Visual Verification Evidence](#visual-verification-evidence). Report any differences from Figma, and do not claim visual compliance without verification.

---

## 12. Testing

New business logic requires tests.

Bug fixes require regression tests.

Agents must not modify tests merely to make failing code pass.

If a test appears incorrect, the agent must explain why.

### Visual Verification Evidence

When an implementation task is verified using the iOS Simulator and visual or behavioral evidence meaningfully demonstrates that its acceptance criteria are satisfied, capture successful screenshots and/or screen recordings and attach them directly to the GitHub Issue being implemented.

Use screenshots to show static UI states. Use screen recordings when interaction, navigation, or a sequence of actions is important to demonstrate. Select only evidence that directly supports relevant acceptance criteria.

Keep evidence reasonably sized for viewing in the Issue. Resize or optimize it when appropriate while preserving readability and verification quality. Avoid unnecessary or duplicate attachments.

Do not create screenshots or recordings solely to provide an attachment when visual evidence has no meaningful value for the task. Evidence should be attached before the implementation is considered ready for review; placing it only in a PR discussion does not satisfy this rule.

---

## 13. Dependencies

Do not add third-party dependencies without explicit approval.

Prefer Apple frameworks.

A new dependency requires an architectural/product justification.

---

## 14. Scope

Agents must not refactor unrelated code while implementing a feature.

If a broader refactor appears necessary:

1. document the problem;
2. explain the proposed solution;
3. create a separate issue if appropriate.

---

## 15. Code Review

Before opening a PR, the implementation agent should verify:

- requirements;
- tests;
- architecture;
- concurrency;
- accessibility;
- error handling;
- performance;
- security.

---

## 16. Human Approval

The following require explicit human approval:

- new third-party dependencies;
- architecture changes;
- persistence model migrations;
- privacy-sensitive functionality;
- network/backend introduction;
- changes to AI permissions/tools;
- changes to product scope;
- release decisions.

---

## 17. Agent Behavior

Agents should prefer:

- small changes;
- explicit reasoning;
- existing abstractions;
- minimal complexity;
- testable code;
- reversible decisions.

Agents should not optimize for:

- number of lines written;
- number of files changed;
- speed at the expense of correctness.

---

## 18. Failure Handling

If an agent cannot confidently implement a requirement:

It must stop and report:

- what it understands;
- what is ambiguous;
- what it attempted;
- what information is missing.

It must not invent requirements.

---

## 19. Principle

The goal is not to maximize autonomous coding.

The goal is to maximize useful engineering work performed safely and predictably by AI agents.
