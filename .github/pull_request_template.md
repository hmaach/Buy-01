## What and why

<!-- One or two sentences. Link the audit criterion this change satisfies. -->

## Checklist before approval

- [ ] Jenkins check is green: tests passed and both SonarQube quality gates passed
- [ ] New code has unit tests (ports mocked, no live infra)
- [ ] No secret, key or .env file in the diff
- [ ] SonarQube issues on the changed files are fixed, or marked "Accept" with a written reason
- [ ] Docs updated if a flow, a stage or a config changed
