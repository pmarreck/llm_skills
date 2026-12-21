---json
{"skill":"writing-nix","description":"Content-addressed derivations and early cutoff","tags":["writing-nix","reference","Nix","content-addressed","CA","derivations","early cutoff"]}
---

# Content-addressed derivations and early cutoff

The `ca-derivations` experimental feature allows a project to opt selected
derivations into floating content addressing. Enabling the feature alone keeps
existing input-addressed derivations input-addressed. An enabled store may gain
schema and build-trace bookkeeping even before a project opts in. [Nix experimental features](https://nix.dev/manual/nix/2.35/development/experimental-features.html#xp-feature-ca-derivations)

## Project opt-in

For a selected derivation that outputs a directory or serialized tree, use
`__contentAddressed = true`, `outputHashMode = "recursive"`, and
`outputHashAlgo = "sha256"`. Omit `outputHash` for a floating output and omit
`__contentAddressed` entirely on the disabled branch. Even an explicit `false`
triggers the Nix feature check. Enable the feature on every evaluator that
needs to evaluate the CA derivation and on each daemon and builder that needs
to realize it. Avoid `contentAddressedByDefault` for a scoped pilot because it
can change the addressing and build inputs of a much larger dependency graph.
[Nix derivation attributes](https://nix.dev/manual/nix/2.35/language/advanced-attributes.html#adv-attr-__contentAddressed)

## Verify early cutoff

Choose a small representative producer and its consumers. Predict which
outputs and consumers should change before each run. Keep the store and
baseline outputs available across the following checks.

1. **Establish parity.** Build the same revision with input addressing and
   content addressing. Match outputs by logical target and output name.
   Check for missing, extra or duplicate keys and compare NAR hashes for
   outputs expected to be identical. Investigate any mismatch.
2. **Change an input while preserving output.** For example, edit a generator
   rule unused by the fixture. Verify the generator actually ran, its output
   path stayed the same and consumers with unchanged inputs were reused.
   Running the same build twice only demonstrates a warm cache hit.
3. **Change the output.** Edit a rule used by one fixture. Verify the new
   bytes and check which consumers rebuilt. Include an unaffected sibling
   when available. Account for other changed dependencies, such as a check
   invoking the modified compiler directly.

Use completed builds to check consumer identities as well as counts. A dry
run can list work that is later reused. Record elapsed time separately and
flag overlapping workloads. Keep the smallest useful regression checks.
A large qualification experiment need not run on every push.

## Qualify the routes

Keep the feature opt-in until the rollout receipt covers all evaluation,
build and output-retrieval routes the project uses, including enabled remote
and CI builders. Exercise an ordinary control and a fresh CA build through the
actual route with local and substitution fallback excluded. Nix 2.34 and
2.35 use different migrations and trace formats. Test mixed-version routes
directly before relying on them. [Nix 2.35 release notes](https://nix.dev/manual/nix/2.35/release-notes/rl-2.35.html#content-addressed-derivations-changes)

Once those routes pass, enable the qualified stages by default. Prioritize
generators with expensive consumers. Preserve input-addressed behavior on
unqualified routes while tracking what still needs proof. Check the full
suite after changing defaults and compare actual elapsed time as well as
reused builds. A reduction in build count alone cannot predict CI duration.

## Host activation and cache reuse

The Nix daemon uses its own configured experimental features. On Nix 2.35.6,
the daemon ignores the client's experimental-feature overrides even for
trusted clients. For an approved Nix 2.35.6 rollout, prepare the store with the
exact candidate Nix version before activating daemon configuration. In the
attended maintenance window, let active store users drain and run the local
store migration. When the current executable matches the candidate, use
`sudo nix --extra-experimental-features ca-derivations store info --store local`.
Require successful exit before activating and run the normal dry-activation
and rollback checks. Nix 2.35.6 takes an exclusive lock for the schema upgrade,
so activating first can make new clients wait for older builds to release the
store. Check the pinned version's procedure for other releases.
[Daemon source](https://github.com/NixOS/nix/blob/2.35.6/src/libstore/daemon.cc#L2618) · [Local store source](https://github.com/NixOS/nix/blob/2.35.6/src/libstore/local-store.cc) · [Activation checks](diagnostics-and-activation.frontmatter.md#nixos-activation-gate)

Cross-store substitution of a floating output requires its build trace as well
as the store object. A cached NAR for an already known output path establishes
only object availability. The deployed Mechatron Attic cache as of December
2026 cannot serve Nix 2.35's CA build traces. Plan around reuse in the same
store until verified publication and substitution of a floating CA output
work through the configured cache from a separate consumer.
[Nix build-trace format](https://nix.dev/manual/nix/2.35/release-notes/rl-2.35.html#content-addressed-derivations-changes) · [Attic CA trace support](https://github.com/zhaofengli/attic/pull/363)
