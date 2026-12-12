# Flow

iOS personal planning app in development, with AI-assisted capabilities planned for a later phase.

Flow is being developed to help users turn tasks, intentions, and constraints into a realistic daily plan — and adapt that plan when reality changes.

## Project Status

🚧 Early development — Phase 3: Planning Engine

## UI and UX Design

[Flow iOS — Today in Figma](https://www.figma.com/design/DbrbIOXfnmmvOKlxu1u8ss/Flow-iOS-—-Today?node-id=0-1) is the authoritative source for UI design and user interaction decisions. See the [Figma implementation rules](AI_RULES.md#figma-ui-and-ux-source-of-truth).

## Vision

Flow is designed to become an adaptive personal planning assistant rather than a traditional todo list.

The user remains in control:
AI proposes, the application validates, and the user decides.

## Technology

The project is built as an experiment with modern Apple technologies:

- Swift 6
- SwiftUI
- Observation
- Swift Concurrency
- SwiftData
- Foundation Models
- App Intents
- WidgetKit
- ActivityKit
- CloudKit
- Swift Testing
- Xcode Cloud

Technologies will be introduced incrementally as the product evolves.

## AI-Driven Development

Flow is also an experiment in AI-agent-driven software development.

AI agents participate in:

- product analysis;
- architecture;
- implementation;
- testing;
- code review;
- documentation;
- release preparation.

Human decisions remain the final authority for product, architecture, and release.

## Architecture

Flow uses a feature-oriented architecture with explicit
Application, Domain, and Infrastructure boundaries.

See [ADR-001](docs/adr/ADR-001-architecture.md) for the full decision.

## Documentation

| Document | Purpose |
|---|---|
| [PRODUCT.md](PRODUCT.md) | Product specification |
| [VISION.md](VISION.md) | Product vision |
| [PERSONAS.md](PERSONAS.md) | Target users |
| [ROADMAP.md](ROADMAP.md) | Development roadmap |
| [DEFINITION_OF_DONE.md](DEFINITION_OF_DONE.md) | Engineering quality criteria |
| [AGENTS.md](AGENTS.md) | Entry point for AI agent instructions |
| [AI_RULES.md](AI_RULES.md) | Rules for AI agents |
| [docs/GIT_WORKFLOW.md](docs/GIT_WORKFLOW.md) | Git workflow |
| [docs/adr/ADR-001-architecture.md](docs/adr/ADR-001-architecture.md) | Initial architecture decision |
| [docs/adr/ADR-002-daily-planning-and-scheduling-model.md](docs/adr/ADR-002-daily-planning-and-scheduling-model.md) | ADR-002 — Daily Planning Model |

## License

TBD
