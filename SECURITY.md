# Security policy

## Automated checks
| Type | Tool | Where |
|---|---|---|
| SAST | Bandit, Semgrep (`p/python`, `p/owasp-top-ten`) | `ci-cd.yml` → job `sast` |
| SAST | GitHub CodeQL | `codeql.yml` |
| Image / dependency scan | Trivy (CRITICAL, HIGH) | `ci-cd.yml` → job `build` |
| DAST | OWASP ZAP API scan on the deployed service | `ci-cd.yml` → job `deploy-and-dast` |
| Dependency updates | Dependabot | `.github/dependabot.yml` |

## Hardening in place
- Container runs as a non-root user (UID 10001), with a read-only root filesystem and no Linux capabilities in Kubernetes.
- Input validation with Pydantic (title length 1–200), so invalid input returns 422.
- No secrets in the repository: the registry push uses the short-lived `GITHUB_TOKEN`, scoped to `packages: write`.

## Reporting a vulnerability
Open a private security advisory on this repository (Security → Advisories).
