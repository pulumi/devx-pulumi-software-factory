# The software factory, delivered as code

This replaces `npm run orchestrate -- up` with a Pulumi Delivery pipeline. Same
five stacks, same order, same post-deploy steps — but Pulumi Cloud runs them on
every push to `main` instead of your laptop running them against your AWS session.

```
                  ┌── cluster ──┐   ┌─ platform ─┐   ┌──────── services ────────┐   ┌─ demo ─┐
push to main ──▶  │  approval   │──▶│            │──▶│  factory ┐               │──▶│ manual │
                  │  gate       │   │  platform  │   │  agent   ├─▶ bootstrap   │   │  seed  │
                  │  llm        │   │            │   │  triage  ┘   └─▶ verify  │   │        │
                  └─────────────┘   └────────────┘   └──────────────────────────┘   └────────┘
```

## What maps to what

| Today | In the pipeline |
| --- | --- |
| `scripts/lib/plan.ts` `UP_ORDER` | Stage `from` chain |
| `orchestrate.ts` stop-on-first-failure | A failed stage stops the run; later stages never start |
| `pulumi up` per stack, serially | `Stacks` entries — three in one group, updating side by side |
| Hand-edited `Pulumi.dev.yaml` stack pointers | `config` on each `Stacks` entry |
| `pulumi config set projectBrief < factory-prompt.md` | `fs.readFileSync("../factory-prompt.md")` at registration |
| `KUBECONFIG=… tsx scripts/bootstrap.ts` | `Job` **bootstrap** |
| `tsx scripts/compat-check.ts` | `Job` **verify** |
| `scripts/seed-issues.sh < examples/items.txt` | `Job` **seed**, behind a manual gate |
| "This can cost ~$2.2/hr. Continue? [y/N]" | `approval()` gate on the `cluster` stage |
| `--only <stack>` | Retry one stage from the run page |

### Why four stages and not one `Stacks` group

All five stacks could go in a single group — they use `StackReference`s, and
Delivery orders a group by its stack references. But a group is **one unit for
retries**: a `triage` failure would re-run the 45-minute GPU bring-up. Stages
give each link its own retry boundary, and let the expensive one sit behind a gate.

`factory`, `agent` and `triage` do share a group. They reference `platform` (and
`triage` also `llm`), never each other, so they update in parallel. That is three
slots of the org concurrency limit.

### Why the gate is `approval()` and not `manual()`

An approval gate shows the approver a **preview of the stack updates**. For a
routine push the preview says the `llm` stack is unchanged and you click through;
for a change that replaces the GPU node group, you see that before it happens.
`manual()` shows no preview. Approval gates need Pro or Enterprise.

## Before this runs

### 1. Target stack config must be readable by the runner

`Pulumi.*.yaml` is git-ignored in this repo, so a fresh checkout on a hosted
runner has no stack config. Two ways out, and the pipeline assumes the second:

- commit the non-secret `Pulumi.<stack>.yaml` files, or
- let the pipeline write the config, which is what the `config` maps above do.

What the pipeline **cannot** write:

- `aws:defaultTags` — `config` takes plain strings only, and this is an object.
  Leave it in the target stack's config file.
- `triage:jevApiKey`, `llm:hfToken` — `config` rejects secrets by design. Put
  them in an ESC environment imported by the target stack.

### 2. AWS credentials come from ESC, not from your shell

`stacks/llm/creds.sh` uses the local `aicr-test` `credential_process` profile.
That does not exist on a runner. Each target stack needs an ESC environment
built on `fn::open::aws-login`, imported in its config file:

```yaml
environment:
  - aws-login/pequod-sandbox
```

The pipeline's service principal must be allowed to open it, or the update fails
with "you do not have permission to open environment".

### 3. The AICR provider is not on PyPI

`stacks/llm` targets AICR 0.4.x; PyPI has `pulumi-labs-nvidia-aicr` **0.3.2**.
Until 0.4.0 ships, the `llm` entry clones and builds the provider in
`preRunCommands`, which is why it runs on `pulumi/pulumi:3.272.0` (Go for
`make provider`) rather than the Python image. That adds several minutes to
every run. Once 0.4.0 is published, pin it in `requirements.txt` and delete the
`image` and `preRunCommands` from the `llm` entry.

### 4. `compat-check.ts` needs a `--from-env` mode

A job's `PULUMI_ACCESS_TOKEN` is scoped to the pipeline stack only, so
`compat-check.ts` cannot shell out to `pulumi stack output` for the five
targets. `jobs/verify.sh` passes the outputs in as `LLM_OUTPUTS`,
`PLATFORM_OUTPUTS` and `SERVICES_OUTPUTS`; the script needs a small change to
read them:

```ts
const fromEnv = argv.includes("--from-env");
const outputs = (stack: string): Outputs => {
  if (fromEnv) {
    if (stack === "llm") return JSON.parse(process.env.LLM_OUTPUTS!);
    if (stack === "platform") return JSON.parse(process.env.PLATFORM_OUTPUTS!);
    return JSON.parse(process.env.SERVICES_OUTPUTS!)[stack];
  }
  /* existing `pulumi stack output` path */
};
```

Its `checkOwnerTags` checks also call AWS. Either pass credentials to the job in
`environment`, or run the job with the contract and reachability checks only.

### 5. The EKS API endpoint must be reachable from the runner

`bootstrap`, `verify` and `seed` all use `kubectl` against the cluster. The node
group gets public IPs, so the API endpoint is almost certainly public — worth
confirming before the first run. If it is private, those three jobs cannot run
on a Pulumi-managed runner.

## Register it

```bash
cd delivery
pulumi package add delivery
npm install
cp Pulumi.main.yaml.example Pulumi.main.yaml
pulumi stack init pequod/software-factory-delivery/main
git add -A && git commit -m "Add the delivery pipeline" && git push
pulumi up
```

`pulumi up` exits with code 10. That is expected: the stages are waiting for a run.

The five target stacks must already exist — Delivery updates stacks, it does not
create them. `pequod/llm/dev`, `pequod/platform/dev`, `pequod/factory/dev`,
`pequod/agent/dev`, `pequod/triage/dev`.

## Teardown

The pipeline only brings the factory up. `npm run orchestrate -- down --yes`
stays the way to tear it down, and the ~$2.2/hr bill runs until you do.
