# 0001 · Validate an entire generation before describing updates

Accepted 2026-12-28 for the hosted Covenant Plan rite.

## Context

The interpreter, compiler and standard library can be released independently.
A single replacement can leave a valid executable beside dependencies with
the wrong ABI. Checking only changed components would miss a removed provider
still required by a retained component. Recovery also needs a way to inspect
an earlier set without weakening ordinary update policy.

## Decision

Accept a bounded canonical manifest of exact artifact identities. Reject
ambiguous separators, control bytes and non-ASCII before conversion to text.
Resolve every requirement against the target set, including unchanged rows.
Use an iterative dependency traversal to reject cycles without recursion.
Check scope on both planning paths. Enforce monotonic sequence and versions
for updates, and reserve earlier generations for explicit rollback requests.
Buffer the explanation until every rule has passed.

Use the same loose Ny bytecode for people and agents. Keep this rite
read-only. The host authenticates the release, protects the admitted input
files, enforces permissions and selects a previously verified rollback point.
It must revalidate the exact approved state before activation.

## Tradeoffs

Exact ABI names are easy to compare and audit. Providers must change the
name when they break compatibility. The planner does not infer compatibility
from version numbers or search a network for missing dependencies. Deployment
tools supply a complete generation. The 128-package limit bounds graph work
and requires larger installations to define independent scopes or evolve
the format. An approved dependency graph still requires host health checks.

## Verification

Run `scripts/test.sh` against the built Ny program. The suite compares a
compiler-only update with a rollback, checks a coordinated ABI transition,
and exercises absent dependencies, cycles, corrupt framing, release ordering
and stale sequences. Verify that rejected plans produce no actions on
standard output. Use the [quick start](../../readme.md) to repeat the
operations interactively.
