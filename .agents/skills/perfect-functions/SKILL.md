---
name: perfect-functions
description: >-
  Design, write, and review functions for local reasoning, explicit
  dependencies, useful signatures, enforced invariants, and one level of
  abstraction. Use when explicitly invoked for function implementation,
  refactoring, API design, or focused function review.
---

# Perfect Functions

Write functions that make the surrounding program easier to reason about. "Perfect" is directional: prefer the clearest
boundary for the current code over mechanical rule compliance.

## The model

- **Honest function:** accesses the outside world only through its parameters (including an explicit receiver). Its
  signature accounts for every input and output. Controlled mutation of a supplied argument or receiver is still honest.
- **Dishonest function:** reads or writes hidden state (globals, clocks, randomness, files, networks, UI, process
  state). Necessary, but infectious—any caller becomes dishonest too. Build core logic from honest functions and inject
  dishonest values or operations at the highest practical boundary.
- **Framework hooks:** invert ordinary abstraction by hiding the call site rather than the implementation (`main`,
  event handlers, frame callbacks). Keep them thin and enter ordinary application code quickly.

## Design functions

- Start at the call site: write the call you wish existed, then implement the boundary it implies.
- Do not wait for duplication (threshold = 1). Extract on first occurrence when it creates a real concept, test seam, or
  abstraction; leave coherent code inline when a new name adds nothing.
- Expose required state through parameters and ask for the weakest capability needed (a span or iterable over a concrete
  container; the specific values over an entire context object).
- Make invalid calls difficult with parameter objects, strong types, result types, or proof objects. A proof object
  must tie to the exact resource or condition it protects, not merely share a type.
- Encode an invariant in a type only if the type preserves it after construction—do not expose mutation that can
  silently break it.
- Separate producing data from acting on it; pick eager results, callbacks, iterators, or streams to fit ownership,
  memory, and caller needs.
- Name functions at the caller's level of intent so the signature predicts the contract without opening the body.

## Write bodies

- Keep every line at one level of abstraction—compose conceptual operations rather than mixing business intent with
  loops, parsing, lookup algorithms, or resource plumbing.
- Extract a lower-level operation when it names a real concept, isolates a side effect, removes fragile detail, or earns
  independent tests (prefer a trusted library algorithm first). Do not split into tiny forwarding helpers merely to
  shorten functions.
- Phase comments often reveal abstraction jumps, but treat them as a prompt to inspect rather than an automatic
  extraction order.

Consult relevant sections of [references/examples.md](references/examples.md) by heading when a boundary, invariant, or
abstraction tradeoff needs clarification.
