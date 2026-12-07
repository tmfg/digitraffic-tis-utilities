###### Digitraffic / Travel Information Services

# ECS Tasks

Collection of containerized tasks to be run in [AWS ECS][aws-ecs].

## VACO External Rules

External rules are [AWS SQS][aws-sqs] triggered [TIS VACO][ft-tis-vaco] rules  which package together external rule
runners with some control logic - usually in form of a Python script - to handle the input and output of each rule.

More practically, each _rule_ is a standalone tool, module or an executable for a specific task, such as converting data
between formats, running validations, downloading additional files etc.


The packaged rules are

 - [`gbfs-entur`](gbfs-entur) [Entur's GBFS Validator](https://github.com/entur/gbfs-validator-java)
 - [`gtfs-canonical`](gtfs-canonical) [Mobility Data's GTFS Canonical GTFS Schedule Validator](https://github.com/MobilityData/gtfs-validator/)
 - [`gtfs2netex-fintraffic`](gtfs2netex-fintraffic) [Fintraffic's GTFS to NeTEx Converter](https://github.com/tmfg/digitraffic-tis-rules-gtfs2netex)
 - [`netex2gtfs-entur`](netex2gtfs-entur) [Entur's NeTEx to GTFS Converter](https://github.com/entur/netex-gtfs-converter-java)
 - [`netex-entur`](netex-entur) [Entur's NeTEx Validator](https://github.com/entur/netex-validator-java)

## Running a rule

Use the provided Justfile:
```shell
just run <rulename>
```
for example:
```shell
just run gtfs-canonical
```

`just run` processes the queued jobs of one rule and exits when its queue is empty.

### GitHub Container Registry login

The `gtfs2netex-fintraffic` image copies the converter from the private image
`ghcr.io/tmfg/digitraffic-tis-rules-gtfs2netex`. Building it (`just build`, `just run` or `just up`) needs a one-time
`docker login ghcr.io`. Without it the build fails with `401 Unauthorized` from `https://ghcr.io/token`.

The registry accepts only a personal access token (classic). Fine-grained tokens do not work. Create one at
<https://github.com/settings/tokens> with the `read:packages` scope only, and authorize it for the `tmfg` organization
if SSO is required. Then log in:

```shell
echo $CR_PAT | docker login ghcr.io -u <github-username> --password-stdin
```

With the GitHub CLI you can reuse its token instead of creating a separate one. This adds the `read:packages` scope to
the `gh` token:

```shell
gh auth refresh -s read:packages
gh auth token | docker login ghcr.io -u <github-username> --password-stdin
```

If the login works but the pull is still denied, ask for read access to the package from a `tmfg` organization admin.

### Running all rules in the background

For manual testing through the UI, start all rule workers once instead of running each rule separately:

```shell
just up                     # build and start all five rules
just up gtfs-canonical      # or only the named rules
just logs netex-entur       # follow the logs (all rules without a name)
just down                   # stop and remove the workers
```

The workers are defined in [`compose.yaml`](compose.yaml). They need the VACO development environment from
`digitraffic-tis-vaco` (`docker compose up` there creates the `tis_tis` network, LocalStack and the queues). Each
worker keeps polling its queue (`IDLE_TIMEOUT_SECONDS`, one hour by default, set it in `.env` to change) and is
restarted after that, so entries submitted through the UI are processed as they arrive. Code and image changes need
another `just up`. Each worker has its own `/app/tmp` volume, because a worker empties it after every job.

## Wrapper runtime settings

The shared `wrapper/app.py` reads these optional environment variables. The infrastructure sets both per environment.

 - `IDLE_TIMEOUT_SECONDS`: unset or `0` exits on the first empty receive. A value above `0` long-polls the queue
   (up to 20 s per call) and exits after that many seconds without messages. An invalid value is treated as `0` with a
   warning.
 - `TASK_PROTECTION_MINUTES`: when set and `ECS_AGENT_URI` is set (Fargate), the task enables ECS scale-in protection
   with this expiry while it processes a job. A failed call is logged and the job still runs, except when ECS is
   already stopping the task (`TASK_STOPPING_OR_STOPPED`): then the message is returned to the queue unstarted and
   the task exits. Unset means no protection calls, as in LocalStack and `just run`.

Regardless of the variables:

 - `/app/tmp` is emptied after each job (`app-tmp` on the host with `just run`).
 - SIGTERM stops receiving. A received but unstarted message is returned to the queue. A running job is left to
   finish, but its message visibility is set to 60 seconds, so if ECS kills the task at the end of the 30-second stop
   timeout, the job is retried after about a minute instead of after the queue visibility timeout.
 - Each job logs `queue_wait rule=<rule> entryId=<id> wait_ms=<ms>`.

## Wrapper tests

```shell
just test
```

Runs pytest in `wrapper-tests/` inside a virtualenv (`.venv-wrapper-tests`) and needs Python 3.12 or later. The tests
live outside `wrapper/`, so they are not copied into the images.

## Development Pointers

 - When composing Dockerfile from multiple other images, the base images **must** match!
 - ENV variables most likely need to be redefined to re-enable the copied tools

## AWS localstack configuration

The rule runner supports [Localstack](https://www.localstack.cloud/) as runtime environment to make executing the rules
simple. The recommended way is to reuse [vaco's](https://github.com/tmfg/digitraffic-tis-vaco) development environment.

To enable this, you need to do the following one-time configuration:

```shell
➜  ~ aws configure --profile localstack
AWS Access Key ID [None]: test
AWS Secret Access Key [None]: test
Default region name [None]: eu-north-1
Default output format [None]:
```

---

Copyright Fintraffic 2023-2024. Licensed under the EUPL-1.2 or later.

[aws-ecs]: https://aws.amazon.com/ecs/
[aws-sqs]: https://aws.amazon.com/sqs/
[ft-tis-vaco]: https://www.fintraffic.fi/fi/digitaalisetpalvelut/fintrafficin-datapalvelut/liikkumisen-tietopalvelut/validointi-ja-konvertointipalvelu
