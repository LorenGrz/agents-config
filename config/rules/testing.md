---
paths:
  - "**/*.test.ts"
  - "**/*.test.tsx"
  - "**/*.spec.ts"
  - "**/*.spec.tsx"
  - "**/*.e2e-spec.ts"
---

# Tests

## Writing tests

- Few and small (ADR 0084): unit tests for the behavior that changed, one per case that matters. No e2e,
  integration or snapshot suites, and no test of what the type checker or the framework already guarantees,
  unless the user asks.
- Test observable behavior, not private implementation.
- Each test is independent and order-free.
- Name by behavior: `should <expected> when <condition>`.
- Cover the happy path and the edge or error cases the change actually touches.
- Mock external systems (network, filesystem, clock, DB) at the boundary.
- Do not weaken assertions or skip cases to make a suite pass.
- Match the project's existing framework and file layout; never switch package managers.

Before the push, run once the CI's lint and typecheck and only the tests of the modules the change touches. The whole
suite runs in the remote CI, not locally (ADR 0084).

To generate a test file, use `unit-test-generator`. To run a suite and fix failures, `execute-test-suite`.
