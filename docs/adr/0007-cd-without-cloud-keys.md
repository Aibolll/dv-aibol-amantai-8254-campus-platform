# ADR 0007: CD and releases without cloud keys in GitHub (Learner Lab)

- Status: accepted
- Date: 2026-12-14
- Variant: dv-aibol-amantai-8254 (AWS Academy Learner Lab, us-east-1)

## Context
The assignment wants:
- merge to main → build → push to the registry → deploy;
- a tag `v*` → a release to "prod" behind a GitHub Environment with approval;
- a documented rollback;
- no long-lived cloud keys in GitHub.

The Learner Lab blocks the normal design:
- IAM cannot be changed, so there is no GitHub OIDC identity provider and no role for GitHub Actions;
- the only AWS credentials are the student's session keys, valid for a few hours;
- the k3s API (6443) is not reachable from the internet (evidence 22).

Pasting session keys into GitHub secrets would mean secrets that expire mid-run, and the risk of a
leak in logs.

## Decision
GitHub builds and proves the artifact. The student deploys it, with the lab credentials, after an
approval recorded in GitHub.

**`cd.yml`:**
- runs on `workflow_run` of `ci`, only when the run succeeded, was a push, and `head_branch == main`;
- builds exactly `workflow_run.head_sha` (the verified commit) with the reusable `build-image.yml`:
  Trivy gate on HIGH/CRITICAL, CycloneDX SBOM, `docker save` tar.gz, `SHA256SUMS`, image ID;
- uploads the artifact (14 days) and a build-provenance attestation.

**`release.yml`** (tag `vX.Y.Z`):
- `verify`: semver tag, the commit is on main, the CHANGELOG has a section for the version;
- the same build, then attestation, then a GitHub Release with all files attached;
- `deploy-production` with `environment: production`: the required reviewer is the student. After
  approval the job writes the deploy plan (tag, commit, image ID, deploy and rollback commands). It holds
  no credentials.

**`ops/deploy.sh X.Y.Z`** (student laptop, lab credentials in env):
1. downloads the release and checks `SHA256SUMS`;
2. `docker load`, then **compares the image ID with the one CI recorded**, so the bits that were scanned
   and attested are the ones pushed;
3. pushes the version tag and the commit tag to ECR (immutable);
4. one `kubectl patch` through SSM (image and change-cause together), then `rollout status`.

`--rollback` and `docs/rollback.md` cover the way back.

**Permissions:**
- `contents: read` everywhere;
- `contents: write` only in the `release` job;
- `id-token: write` + `attestations: write` only in the `attest` jobs.

`id-token: write` is used only to sign the attestation with Sigstore (GitHub OIDC → Fulcio
certificate); it grants no access to AWS or any cloud account.

**Third-party actions** are pinned to commit SHAs (checkout, upload/download-artifact,
attest-build-provenance). Trivy runs as a container pinned by digest.

## Consequences
- **Gap vs. the assignment:** "merge to main → push to ECR → deploy" is split. GitHub does build, scan, sign
  and approve; the push and the deploy are one command run by the student. The approval and the deploy
  plan are recorded in the Actions run, and the deploy is recorded in `rollout history` (change-cause).
- A forgotten deploy leaves the cluster on the previous version: the risk is drift, not breakage.
  `kubectl get deploy -o wide` and `/info` show the running version.
- Old releases without a pipeline: `v0.1.0` predates the workflows, so its GitHub Release was created
  with `gh release create` from the CHANGELOG, without pipeline artifacts. It is marked as such.

## What a production setup would use instead
- An IAM role trusted by GitHub OIDC (`token.actions.githubusercontent.com`, `sub` limited to
  `repo:<org>/<repo>:environment:production`) with `ecr:PutImage` on this one repository only. No keys.
- Push to ECR from Actions, signed with cosign (keyless), verified by an admission policy (Kyverno /
  sigstore policy-controller) in the cluster.
- GitOps: ArgoCD or Flux in the cluster pulls the new tag from a config repo (pull-based, no inbound
  access to the API server). The approval is a PR to the config repo or Argo sync windows. Rollback =
  revert of the config commit.
