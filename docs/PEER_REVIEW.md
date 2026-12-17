# Peer review guide

You are graded on the **feedback you give**. Good reviews are specific, explain *why*, suggest a fix,
and stay respectful. Aim for 4–8 comments on a classmate's PR: a mix of questions, suggestions and praise.

## Checklist to go through

**Functionality**
- Does the PR do what the linked issue asks? Is there a `Closes #N`?
- Are error cases handled (missing resource → 404, invalid input → 400/422)?

**Code quality**
- Clear names, no dead code or leftover `print()` debugging.
- Functions small and focused; no duplicated logic.

**Tests**
- Are new behaviours covered by tests, including failure paths?
- Do the CI checks pass?

**DevOps**
- Dockerfile: small base image, multi-stage, non-root user, `.dockerignore`, pinned versions?
- Kubernetes: readiness/liveness probes, resource requests/limits, no `latest` tag in production?
- CI: does it fail on test or security failures, or only report them?

**Security**
- No secrets, tokens or passwords committed. Credentials passed as CI secrets.
- Input validated; no `eval`, `shell=True`, SQL string concatenation, `debug=True`.

**Observability**
- Do logs include enough context (path, status, duration, trace id)? Are they structured (JSON)?
- Do metric labels use route templates (`/items/{id}`) rather than raw paths (prevents label explosion)?

## Comment formula

> **What** I noticed → **why** it matters → **suggestion** (with a code snippet if possible).

Prefix to show weight: `nit:` (minor), `suggestion:`, `question:`, `issue:` (should be fixed before merge), `praise:`.

## Example comments

- `issue:` *In the Dockerfile the app runs as root. If the container is compromised, the attacker has root inside it.
  Could you add `RUN useradd -u 10001 app` and `USER 10001` before `CMD`?*
- `suggestion:` *The metrics use `request.url.path` as a label, so `/users/1`, `/users/2`… each create a new time
  series. Using the route template (`request.scope["route"].path`) keeps the cardinality small.*
- `question:` *What happens if `POST /items` gets an empty name? I couldn't find a test for it. Would a
  `422` test be worth adding?*
- `suggestion:` *The pipeline pushes the image even when the Trivy scan finds CRITICAL issues. Maybe set
  `exit-code: 1` for CRITICAL so the push is blocked?*
- `nit:` *`requirements.txt` has unpinned versions; pinning (`fastapi==x.y.z`) makes builds reproducible.*
- `praise:` *Nice idea to put the trace id in the response header, it makes debugging from the client side much easier.*

## Summary comment (when submitting the review)

> Thanks for the PR! The API is clean and the tests cover the main paths. Two things I'd change before merging:
> running the container as non-root, and adding a test for invalid input. The rest are small suggestions.
> Happy to look again after the update.

## Receiving a review

Reply to each comment (agree and fix, or explain your choice politely), push the fixes to the same
branch, and mark conversations as resolved. Thank the reviewer.
