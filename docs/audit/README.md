# Audit evidence

- `2026-09-08-midpoint-review.md`: findings, scope, priorities, and alternatives.
- `baseline-tests.log`: existing 59 tests passed.
- `RegressionProbes.swift`: five desired-behavior probes; all five failed on commit 6f6617e. Kept outside the normal test target because production fixes were not part of this review.
- `ProcessProbes.swift` / `process-probes.log`: bounded cancellation/pipe demonstrations, no model inference.

To reproduce the regression probes, temporarily copy RegressionProbes.swift into Tests/RSSCoreTests, run `rtk swift test --filter audit`, then remove only that temporary copy. The expected result on the audited commit is five failures. Do not mistake the audit's expected failures for a repaired baseline.

Run the bounded process checks with `rtk swift docs/audit/ProcessProbes.swift`.
