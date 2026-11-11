// Smallest possible Delivery pipeline: one source, one stage, one job.
// No stacks, no cloud credentials, no gate — it exists to prove that Pulumi
// Cloud can read the repo and run a release end to end, in seconds.

import * as pulumi from "@pulumi/pulumi";
import * as delivery from "@pulumi/delivery";

const cfg = new pulumi.Config();
const repository = cfg.get("repository") ?? "pulumi/pjy-backup";
const branch = cfg.get("branch") ?? "delivery-as-code";

const src = new delivery.GitHubSource("src", { repository, branch, trigger: true });

const pipeline = new delivery.Pipeline("smoke", {
    program: { source: src, directory: "delivery-smoke" },
});

const only = new delivery.Stage("smoke", { pipeline });

new delivery.Job("hello", {
    stage: only,
    source: src,
    directory: "delivery-smoke",
    command: "sh hello.sh",
});

export const release = pipeline.releaseNumber;
export const commit = src.commit;
