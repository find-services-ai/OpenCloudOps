# Deploy Mission Control on the Raspberry Pi 5 (Stage 0)

Stage 0 of the hosting plan in [MISSION_CONTROL.md](MISSION_CONTROL.md): the
OpenCloudOps API, the Mission Control console, an OpenTelemetry collector and
Jaeger, all on the Pi 5 (`p1-desktop`, Ubuntu Server 24.04 on NVMe). Cost: $0.
Nothing here creates a cloud resource or a paid account.

Budget about an hour. Every step has a check; stop at the first one that fails.

## 0. Before you start (5 min)

```bash
docker --version && docker compose version   # Compose must be 2.24 or later
free -h && df -h /                            # want ~1 GB RAM and ~3 GB disk free
sudo ss -ltnp | grep -E ':(8081|4318|16686)\b' || echo "ports free"
```

The Nextcloud stack already uses Docker and Caddy holds ports 80 and 443;
this stack uses 8081, 4318 and 16686 on 127.0.0.1 only, so the two don't clash.
If Compose is older than 2.24: `sudo apt-get update && sudo apt-get install docker-compose-plugin`.

## 1. Get the code (5 min)

```bash
mkdir -p ~/axiom_workspace && cd ~/axiom_workspace
git clone https://github.com/find-services-ai/OpenCloudOps.git
cd OpenCloudOps && git log --oneline -1
```

## 2. Make the ingest token (2 min)

```bash
cp .env.example .env
sed -i "s/^OCC_INGEST_TOKEN=.*/OCC_INGEST_TOKEN=$(openssl rand -hex 32)/" .env
chmod 600 .env
```

`.env` is git-ignored. Bots send this token to post events; without it the
overlay refuses to start, so ingest can never be silently off.

## 3. Build and start (15-25 min, first build is the slow part)

```bash
make pi-up
docker compose -f docker-compose.yml -f docker-compose.pi.yml ps
```

All three services should show `running`, every port on `127.0.0.1`.

## 4. Smoke test (1 min)

```bash
make pi-smoke
```

Expect `6 passed, 0 failed`. It posts one event marked "demo" as
`home-nas-ops`, so the console has something to show.

## 5. See it from your phone and laptop (10 min)

The stack listens on the Pi only. Tailscale's free Personal plan (up to 6
users, unlimited personal devices, $0 per tailscale.com/pricing, Dec 2026)
puts it on a private network that only your devices can reach:

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up            # opens a sign-in link; sign in with your own account
sudo tailscale serve --bg 8081
tailscale serve status       # prints https://p1-desktop.<your-tailnet>.ts.net
```

Install the Tailscale app on your phone and laptop, sign in with the same
account, then open `https://p1-desktop.<your-tailnet>.ts.net/console`.
Don't use `tailscale funnel`: that would put the console on the public internet.

## 6. Wire the first real bot (10 min)

`home-nas-ops` already runs on the Pi (hourly WhatsApp sorter, 3 AM backup).
Make it report. In `crontab -e`, wrap the existing jobs:

```cron
OCC_ENV_FILE=/home/<you>/axiom_workspace/OpenCloudOps/.env
EMIT=/home/<you>/axiom_workspace/OpenCloudOps/scripts/occ_emit.sh
# hourly sorter: heartbeat on success, ask for help on failure
0 * * * * python3 ~/pi5-home-nas/organize_whatsapp.py && $EMIT home-nas-ops heartbeat "Sorter ran" || $EMIT home-nas-ops needs_human "Sorter failed, check the log"
# nightly backup
0 3 * * * ~/pi5-home-nas/backup_to_sd.sh && $EMIT home-nas-ops task_finished "NVMe to SD backup done" || $EMIT home-nas-ops needs_human "Backup to SD failed"
```

Keep your existing paths and log redirects; only add the `&& ... || ...` part.
`occ_emit.sh` never fails the job it wraps: if Mission Control is down the
bot keeps working. Next hour, the console should show `home-nas-ops` as
working or idle with a real (not "demo") event.

## Day 2 operations

| Task | Command |
|---|---|
| Stop, keep data | `make pi-down` |
| Start again | `make pi-up` |
| Update to latest main | `git pull && make pi-up` |
| Change the org chart | edit `firm/firm.yaml`, then `docker compose -f docker-compose.yml -f docker-compose.pi.yml restart opencloudops` |
| Logs | `docker compose -f docker-compose.yml -f docker-compose.pi.yml logs -f opencloudops` |
| Rotate the token | new value in `.env`, `make pi-up`, update every bot |

**Don't run `make down` on the Pi.** It is the laptop demo target and runs
`docker compose down -v`, which deletes the event log and memories volumes.

Measured on a test run (an x86 machine, not the Pi): about 90 MB of RAM for all three containers at idle;
the overlay caps them at 512 MB / 256 MB / 512 MB.

## Roll back

`make pi-down`, then `sudo tailscale serve reset` if you set up remote access.
Nothing outside this folder, the Docker volumes and Tailscale was changed.
