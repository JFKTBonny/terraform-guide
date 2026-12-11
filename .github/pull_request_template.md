## What and why

<!-- What does this change, and why? Link the issue/ticket. -->

## Stacks affected

<!-- CI posts a plan comment per stack. List them and summarize. -->

| Stack | Summary | Destroys/replacements (explain each) |
|---|---|---|
| `live/dev/...` | | |

## Checklist

**Plan**
- [ ] Every `destroy` and `-/+ replace` in the plans is explained above
- [ ] No unexpected changes in stacks I didn't mean to touch

**Code**
- [ ] Renames/moves use `moved`; adoptions use `import`; removals use `removed`
- [ ] New variables have `type`, `description`, and `validation` where inputs can be wrong
- [ ] `for_each` keys are stable and known at plan time
- [ ] No hardcoded account IDs, ARNs or IDs

**Safety**
- [ ] No secrets in code or tfvars; sensitive outputs marked
- [ ] Stateful resources protected (`prevent_destroy` / deletion protection / `force_destroy = false`)
- [ ] IAM follows least privilege; no new `0.0.0.0/0` exposure

**Hygiene**
- [ ] Provider/module versions pinned; lock files updated for all platforms (`make lock`)
- [ ] Module READMEs regenerated (`make docs`); tests added/updated (`make test`)
