---
name: secure-ssh-tunnels
description: >-
  Configure, manage, and harden SSH tunnels for AI infrastructure, remote model
  inference (llama-server/vLLM), edge compute clusters (e.g. NVIDIA DGX Spark),
  and peripheral streaming (webcams/sensors). Use when creating local port forwarding (-L),
  reverse port forwarding (-R), dynamic proxies (-D), or declarative ~/.ssh/config profiles.
metadata:
  added: "2026-10-22"
  updated: "2026-12-28"
  review-by: "2027-06-28"
  volatility: "tooling"
  status: "active"
  lang: "en"
  origin: "own"
---

# Secure SSH Tunnels Runbook

This skill provides hardened, deterministic procedures for establishing encrypted port forwarding tunnels between local development machines and remote AI servers/edge clusters.

---

## 1. Core Security & Reliability Principles

1. **Strict Loopback Binding**: Always bind forwarded ports explicitly to `127.0.0.1` on both ends, e.g. `-L 127.0.0.1:8080:127.0.0.1:8080`. Bare forms like `-L 8080:localhost:8080` or `-L 8080:127.0.0.1:8080` leave the local bind interface to configuration: OpenSSH uses loopback by default, but `GatewayPorts yes` or `-g` makes them listen on every interface and may expose unauthenticated inference endpoints to the local network.
2. **Non-Interactive Flag (`-N`)**: Prevent shell execution or command running when the session exists only to route traffic.
3. **Fail-Fast Detection (`ExitOnForwardFailure yes`)**: Ensure the SSH process terminates immediately with an error code if the local or remote port cannot be bound.
4. **Active Keepalive**: Prevent idle state firewalls and router NAT timeouts from dropping connections:
   `-o ServerAliveInterval=30 -o ServerAliveCountMax=3`

---

## 2. Standard Recipes

### Recipe A: Local Forwarding for Remote Inference (`-L`)
Forward remote model inference ports (e.g., `llama-server` on ports `8080` and `8084`) to your local laptop:

```bash
# Foreground execution (for active monitoring):
ssh -N -o ExitOnForwardFailure=yes \
    -o ServerAliveInterval=30 -o ServerAliveCountMax=3 \
    -L 127.0.0.1:8080:127.0.0.1:8080 \
    -L 127.0.0.1:8084:127.0.0.1:8084 \
    <user>@<remote_host>

# Background daemon execution:
ssh -f -N -o ExitOnForwardFailure=yes \
    -o ServerAliveInterval=30 -o ServerAliveCountMax=3 \
    -L 127.0.0.1:8080:127.0.0.1:8080 \
    <user>@<remote_host>
```

### Recipe B: Reverse Forwarding for Edge Peripherals (`-R`)
Stream a local peripheral (e.g. laptop webcam feed on port `8082`) into a remote AI server without opening router inbound ports:

```bash
ssh -N -o ExitOnForwardFailure=yes \
    -o ServerAliveInterval=30 -o ServerAliveCountMax=3 \
    -R 127.0.0.1:8082:127.0.0.1:8082 \
    <user>@<remote_host>
```

### Recipe C: Declarative `~/.ssh/config` Profile (Recommended)
Instead of typing lengthy CLI flags, define declared host profiles with automated port forwarding and socket reuse (`ControlMaster`).
See: [Declarative SSH Config Templates](./references/ssh-config-templates.md)

---

## 3. Port Conflict & Zombie Cleanup

When a tunnel fails to bind with `bind [127.0.0.1]:8080: Address already in use`:

```bash
# 1. Identify the blocking process:
lsof -i :8080
# or: ss -tulpn | grep 8080

# 2. Only if that process is your own ssh tunnel, stop it by the PID shown above:
ps -p <PID> -o pid,user,args
kill <PID>
```
Do not use `fuser -k 8080/tcp`: it kills whatever holds the port, even an unrelated service.

For advanced debugging and socket teardown, see: [SSH Tunnel Troubleshooting](./references/troubleshooting.md)
