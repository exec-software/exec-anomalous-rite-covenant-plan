# Covenant Plan

Covenant Plan is the read-only Anomalous rite that checks a complete
package generation and explains the change from an installed generation.
A single compiler update can retain the existing interpreter and libraries.
The same rules apply when a person or an agent proposes the change.

The v1 release candidate runs in the hosted Ny interpreter. It checks the
manifest and dependency graph. **A successful plan grants no permission to
install or roll back.** The Covenant host owns release authentication,
artifact measurement, approval, activation and recovery.

## Try a compiler-only update

Use Bash, standard Linux utilities and a flat Linux NIL SDK with
`nilcompiler`, `nilinterpreter` and `nilstd`. The checked development
SDK was built from [exec-nilf at 7666887](https://github.com/exec-software/exec-nilf/tree/76668871ca2a4da85434397f6640cb777ea52cdb).

```bash
export NIL_SDK=/absolute/path/to/sdk
scripts/build.sh build/covenant-plan.nil
rite=("$NIL_SDK/nilinterpreter" --no-ai --strict-bounds build/covenant-plan.nil --)
"${rite[@]}" verify tests/initial.covenant
"${rite[@]}" plan - tests/initial.covenant
"${rite[@]}" plan tests/initial.covenant tests/update.covenant
"${rite[@]}" rollback tests/update.covenant tests/initial.covenant
scripts/test.sh
```

The examples use placeholder digests for syntax and policy tests.
The forward comparison prints the following plan.

```text
change nilf-compiler v1-rc.1 -> v1
keep nilf-interpreter v1
plan 1 -> 2 | add 0 change 1 keep 1 remove 0
```

In a complete checkout, use `.execute/djinn.an check --project "$PWD"`,
then the corresponding `build`, `test` and `package` commands. The Djinn
`project-unit` recipe packages tracked source inputs from the Git index.
The source archive can be built directly with `scripts/build.sh`.

## Manifest format

Use a regular file of at most 65,536 bytes. Write printable ASCII with
exactly one space between fields and an LF after each line, including
the last one. Omit blank lines, comments and trailing spaces.

```text
covenant-1 ENV CHANNEL PLATFORM SEQUENCE
NAME VERSION ABI SIZE SHA256 REQUIRES
```

- The header sets the environment, release channel, target platform and
  sequence from 1 through 2,147,483,647.
- Supply 1 to 128 package rows. Each name must sort strictly after the
  previous name in ASCII byte order.
- Environment, channel, platform, package names and ABI names match
  `[a-z][a-z0-9-]{0,63}`. Versions are `vN` or `vN-rc.M`. Each number
  is a positive decimal with no leading zeros or sign.
- Size is 1 through 536,870,912 bytes. SHA-256 uses 64 lowercase hex
  digits. The host must compare both to the actual artifact.
- Requirements are `-` for none or a comma-separated list such as
  `nilf-interpreter@vm,nilf-stdlib@core`. Each dependency name appears
  at most once per row. Its row must exist and provide that exact ABI.
  Self-dependencies and longer cycles are refused.

## Operating contract

`verify FILE` checks one complete generation. `plan OLD NEW` checks both
generations, requires an identical scope and an increasing sequence, and
rejects a lower package version or changed row bytes under the same version.
Changing the order of requirements changes the row. A final release follows
all its candidates. `plan - NEW` describes an initial installation.

`rollback CURRENT OLD` permits earlier versions without requiring a newer
sequence. The host must independently restrict this operation to a known,
authorized recovery point in the same scope. This rite has no access to
installation history. It cannot detect reuse of an edition removed from
the previous generation.

An exit status of zero indicates acceptance, one indicates refusal and two
indicates incorrect CLI usage. Human-readable output is for review. Callers
must treat any failure or interruption as a refusal. Supply the exact
host-controlled bytes used for authorization and keep their parent directory
private. See [ADR 0001](docs/adr/0001-generation-plan.md).

Released under the [MIT license](license).
