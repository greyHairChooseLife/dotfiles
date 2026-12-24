#!/usr/bin/env python3
"""lazydocker info-in-nvim 용 Summary 탭 생성기.

사용법: summary.py <container|image|volume|network> <id-or-name>

출력 구성:
1. 재구성한 생성/실행 명령 (docker run / docker compose up / docker pull /
   docker volume create / docker network create 추정본)
2. lazydocker Config 패널 요약본 (ID, Name, Image, Command, Labels 등)
"""

import datetime
import json
import os
import shlex
import subprocess
import sys


def inspect(kind, target):
    cmds = {
        "container": ["docker", "inspect", target],
        "image": ["docker", "image", "inspect", target],
        "volume": ["docker", "volume", "inspect", target],
        "network": ["docker", "network", "inspect", target],
    }
    r = subprocess.run(cmds[kind], capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stderr.strip(), file=sys.stderr)
        sys.exit(1)
    return json.loads(r.stdout)[0]


def pad(label, width):
    return label.ljust(width)


def fmt_map(m, padding):
    if not m:
        return "none"
    items = "\n".join(" " * padding + f"{k}: {m[k]}" for k in sorted(m))
    return "\n" + items


def human_size(n):
    units = ["B", "KB", "MB", "GB", "TB", "PB"]
    v = float(n)
    i = 0
    while v >= 1000 and i < len(units) - 1:
        v /= 1000
        i += 1
    if i == 0:
        return f"{int(n)}B"
    return f"{v:.2f}".rstrip("0").rstrip(".") + units[i]


# ---------------------------------------------------------------------------
# 재구성한 생성/실행 명령
# ---------------------------------------------------------------------------

def container_run_command(d):
    cfg = d.get("Config") or {}
    hc = d.get("HostConfig") or {}
    labels = cfg.get("Labels") or {}

    # Compose로 만든 컨테이너: 라벨에서 compose 파일과 프로젝트를 복원한다.
    config_files = labels.get("com.docker.compose.project.config_files")
    if config_files:
        parts = ["docker", "compose"]
        for f in config_files.split(":"):
            parts += ["-f", f]
        parts += ["-p", labels.get("com.docker.compose.project", "")]
        parts += ["up", "-d", labels.get("com.docker.compose.service", "")]
        return shlex.join(parts)

    parts = ["docker", "run", "-d", "--name", d["Name"].lstrip("/")]
    hostname = cfg.get("Hostname") or ""
    if hostname and hostname != d["Id"][:12]:
        parts += ["--hostname", hostname]
    for e in cfg.get("Env") or []:
        parts += ["-e", e]
    for k in sorted(labels):
        parts += ["--label", f"{k}={labels[k]}"]
    for b in hc.get("Binds") or []:
        parts += ["-v", b]
    seen_ports = set()
    for port, bindings in (hc.get("PortBindings") or {}).items():
        for b in bindings or []:
            hp = b.get("HostPort", "")
            if not hp:
                continue
            ip = b.get("HostIp", "")
            spec = f"{hp}:{port}" if ip in ("", "0.0.0.0", "::") else f"{ip}:{hp}:{port}"
            if spec not in seen_ports:
                seen_ports.add(spec)
                parts += ["-p", spec]
    restart = hc.get("RestartPolicy") or {}
    if restart.get("Name") and restart["Name"] != "no":
        r = restart["Name"]
        if restart.get("MaximumRetryCount"):
            r += f":{restart['MaximumRetryCount']}"
        parts += ["--restart", r]
    for net in (d.get("NetworkSettings") or {}).get("Networks") or {}:
        if net not in ("bridge", "none", "host"):
            parts += ["--network", net]
    if hc.get("AutoRemove"):
        parts.append("--rm")
    if hc.get("Privileged"):
        parts.append("--privileged")
    for cap in hc.get("CapAdd") or []:
        parts += ["--cap-add", cap]
    for cap in hc.get("CapDrop") or []:
        parts += ["--cap-drop", cap]
    for dev in hc.get("Devices") or []:
        spec = dev.get("PathOnHost", "")
        if dev.get("PathInContainer") and dev["PathInContainer"] != spec:
            spec += ":" + dev["PathInContainer"]
        if dev.get("CgroupPermissions"):
            spec += ":" + dev["CgroupPermissions"]
        parts += ["--device", spec]
    for h in hc.get("ExtraHosts") or []:
        parts += ["--add-host", h]
    for dns in hc.get("Dns") or []:
        parts += ["--dns", dns]
    if cfg.get("User"):
        parts += ["--user", cfg["User"]]
    if cfg.get("WorkingDir"):
        parts += ["-w", cfg["WorkingDir"]]
    if cfg.get("Tty"):
        parts.append("-t")
    if cfg.get("OpenStdin"):
        parts.append("-i")
    if cfg.get("Entrypoint"):
        parts += ["--entrypoint", " ".join(cfg["Entrypoint"])]
    parts.append(cfg.get("Image", ""))
    parts += cfg.get("Cmd") or []
    return shlex.join(parts)


def image_run_command(d):
    tags = d.get("RepoTags") or []
    if not tags:
        return "# no tag (dangling image)"
    return f"# inferred from tag; original pull/build command is not recorded\ndocker pull {shlex.quote(tags[0])}"


def volume_run_command(d):
    parts = ["docker", "volume", "create"]
    if d.get("Driver") and d["Driver"] != "local":
        parts += ["--driver", d["Driver"]]
    for k in sorted(d.get("Options") or {}):
        parts += ["--opt", f"{k}={d['Options'][k]}"]
    for k in sorted(d.get("Labels") or {}):
        parts += ["--label", f"{k}={d['Labels'][k]}"]
    parts.append(d.get("Name", ""))
    return shlex.join(parts)


def network_run_command(d):
    parts = ["docker", "network", "create"]
    if d.get("Driver") and d["Driver"] != "bridge":
        parts += ["--driver", d["Driver"]]
    for c in (d.get("IPAM") or {}).get("Config") or []:
        if c.get("Subnet"):
            parts += ["--subnet", c["Subnet"]]
        if c.get("Gateway"):
            parts += ["--gateway", c["Gateway"]]
        if c.get("IPRange"):
            parts += ["--ip-range", c["IPRange"]]
    if d.get("EnableIPv6"):
        parts.append("--ipv6")
    if d.get("Internal"):
        parts.append("--internal")
    if d.get("Attachable"):
        parts.append("--attachable")
    for k in sorted(d.get("Options") or {}):
        parts += ["--opt", f"{k}={d['Options'][k]}"]
    for k in sorted(d.get("Labels") or {}):
        parts += ["--label", f"{k}={d['Labels'][k]}"]
    parts.append(d.get("Name", ""))
    return shlex.join(parts)


# ---------------------------------------------------------------------------
# Config 패널 요약본
# ---------------------------------------------------------------------------

def container_summary(d):
    cfg = d.get("Config") or {}
    lines = [container_run_command(d), ""]
    lines.append(pad("ID:", 10) + d.get("Id", ""))
    lines.append(pad("Name:", 10) + d.get("Name", "").lstrip("/"))
    lines.append(pad("Image:", 10) + cfg.get("Image", ""))
    cmdline = " ".join([d.get("Path", "")] + (d.get("Args") or []))
    lines.append(pad("Command:", 10) + cmdline)
    lines.append(pad("Labels:", 10) + fmt_map(cfg.get("Labels") or {}, 10))

    mounts = d.get("Mounts") or []
    lines.append(pad("Mounts:", 10) + ("none" if not mounts else ""))
    for m in mounts:
        if m.get("Type") == "volume":
            lines.append(" " * 10 + f"volume: {m.get('Name', '')}")
        else:
            lines.append(" " * 10 + f"{m.get('Type')}: {m.get('Source', '')}:{m.get('Destination', '')}")

    ports = []
    for port, bindings in ((d.get("NetworkSettings") or {}).get("Ports") or {}).items():
        for b in bindings or []:
            if b.get("HostPort"):
                line = f"{b['HostPort']}: {port}"
                if line not in ports:
                    ports.append(line)
    if ports:
        lines.append(pad("Ports:", 10))
        lines += [" " * 10 + p for p in ports]
    else:
        lines.append(pad("Ports:", 10) + "none")
    return "\n".join(lines)


def image_summary(d, target):
    lines = [image_run_command(d), ""]
    tags = d.get("RepoTags") or []
    name = "<none>"
    if tags:
        t = tags[0]
        name = t[: t.rindex(":")] if ":" in t.rsplit("/", 1)[-1] else t
    lines.append(pad("Name:", 10) + name)
    lines.append(pad("ID:", 10) + d.get("Id", ""))
    lines.append(pad("Tags:", 10) + ", ".join(tags))
    lines.append(pad("Size:", 10) + human_size(d.get("Size") or 0))
    created_raw = d.get("Created") or 0
    if isinstance(created_raw, str):
        created = datetime.datetime.fromisoformat(created_raw.replace("Z", "+00:00")).astimezone()
    else:
        created = datetime.datetime.fromtimestamp(created_raw)
    lines.append(pad("Created:", 10) + created.strftime("%a, %d %b %Y %H:%M:%S %Z"))
    lines.append("")

    fmt = '{{printf "%s\t%s\t%s\t%s" .ID .Tags .Size .CreatedBy}}'
    r = subprocess.run(["docker", "history", "--format", fmt, target],
                       capture_output=True, text=True)
    if r.returncode == 0:
        for row in r.stdout.splitlines():
            f = row.split("\t", 3)
            if len(f) == 4:
                lines.append(f"{f[0]:12} {f[1] or '<missing>':20} {f[2]:>10}  {f[3]}")
    return "\n".join(lines)


def volume_summary(d):
    lines = [volume_run_command(d), ""]
    lines.append(pad("Name:", 15) + (d.get("Name") or ""))
    lines.append(pad("Driver:", 15) + (d.get("Driver") or ""))
    lines.append(pad("Scope:", 15) + (d.get("Scope") or ""))
    lines.append(pad("Mountpoint:", 15) + (d.get("Mountpoint") or ""))
    lines.append(pad("Labels:", 15) + fmt_map(d.get("Labels") or {}, 15))
    lines.append(pad("Options:", 15) + fmt_map(d.get("Options") or {}, 15))
    status = d.get("Status") or {}
    if status:
        lines.append(pad("Status:", 15))
        lines += [" " * 15 + f"{k}: {status[k]}" for k in sorted(status)]
    else:
        lines.append(pad("Status:", 15) + "n/a")
    usage = d.get("UsageData") or {}
    if usage:
        lines.append(pad("RefCount:", 15) + str(usage.get("RefCount", "")))
        lines.append(pad("Size:", 15) + human_size(usage.get("Size") or 0))
    return "\n".join(lines)


def network_summary(d):
    lines = [network_run_command(d), ""]
    lines.append(pad("ID:", 15) + (d.get("Id") or ""))
    lines.append(pad("Name:", 15) + (d.get("Name") or ""))
    lines.append(pad("Driver:", 15) + (d.get("Driver") or ""))
    lines.append(pad("Scope:", 15) + (d.get("Scope") or ""))
    lines.append(pad("EnabledIPV6:", 15) + str(bool(d.get("EnableIPv6"))).lower())
    lines.append(pad("Internal:", 15) + str(bool(d.get("Internal"))).lower())
    lines.append(pad("Attachable:", 15) + str(bool(d.get("Attachable"))).lower())
    lines.append(pad("Ingress:", 15) + str(bool(d.get("Ingress"))).lower())
    containers = d.get("Containers") or {}
    if containers:
        lines.append(pad("Containers:", 15))
        for _, c in sorted(containers.items(), key=lambda kv: kv[1].get("Name", "")):
            lines.append(" " * 15 + f"{c.get('Name', '')}: {c.get('EndpointID', '')}")
    else:
        lines.append(pad("Containers:", 15) + "none")
    lines.append(pad("Labels:", 15) + fmt_map(d.get("Labels") or {}, 15))
    lines.append(pad("Options:", 15) + fmt_map(d.get("Options") or {}, 15))
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# source: 이 항목을 정의한 compose 파일과 Dockerfile 찾기
# ---------------------------------------------------------------------------

def compose_files_from_labels(labels):
    raw = (labels or {}).get("com.docker.compose.project.config_files")
    if not raw:
        return []
    return [p for p in raw.split(":") if p and os.path.isfile(p)]


def dockerfile_from_compose(files, project, service):
    if not files or not service:
        return None
    cmd = ["docker", "compose"]
    for f in files:
        cmd += ["-f", f]
    if project:
        cmd += ["-p", project]
    cmd += ["config", "--format", "json"]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        return None
    try:
        cfg = json.loads(r.stdout)
    except json.JSONDecodeError:
        return None
    svc = ((cfg.get("services") or {}).get(service)) or {}
    build = svc.get("build") or {}
    context = build.get("context")
    if not context:
        return None
    dockerfile = build.get("dockerfile") or "Dockerfile"
    path = dockerfile if os.path.isabs(dockerfile) else os.path.join(context, dockerfile)
    path = os.path.normpath(path)
    return path if os.path.isfile(path) else None


def resolve_from_labels(labels):
    files = compose_files_from_labels(labels)
    result = []
    for i, f in enumerate(files):
        result.append((f, "Compose" if i == 0 else f"Compose{i + 1}"))
    df = dockerfile_from_compose(
        files,
        (labels or {}).get("com.docker.compose.project"),
        (labels or {}).get("com.docker.compose.service"),
    )
    if df:
        result.append((df, "Dockerfile"))
    return result


def fallback_file(name, lines):
    os.makedirs("/tmp/lazydocker", exist_ok=True)
    safe = "".join(c if c.isalnum() or c in "._-" else "_" for c in name) or "unknown"
    path = f"/tmp/lazydocker/no-source-{safe}.txt"
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")
    return [(path, "Source")]


def container_labels(d):
    return (d.get("Config") or {}).get("Labels") or {}


def resolve_source(kind, target):
    if kind == "container":
        d = inspect("container", target)
        res = resolve_from_labels(container_labels(d))
        if res:
            return res
        cfg = d.get("Config") or {}
        lines = [
            "# No local compose file or Dockerfile found for this container.",
            "# Docker does not record the original run/build command.",
            "",
            f"Image: {cfg.get('Image', '')}",
        ]
        src = container_labels(d).get("org.opencontainers.image.source")
        if src:
            lines.append(f"Source: {src}")
        return fallback_file(d.get("Name", target).lstrip("/"), lines)

    if kind == "image":
        d = inspect("image", target)
        r = subprocess.run(["docker", "ps", "-aq", "--filter", f"ancestor={target}"],
                           capture_output=True, text=True)
        for cid in r.stdout.split():
            res = resolve_from_labels(container_labels(inspect("container", cid)))
            if res:
                return res
        labels = (d.get("Config") or {}).get("Labels") or {}
        lines = [
            "# No local compose file or Dockerfile found for this image.",
            "# Docker does not record the original pull/build command.",
            "",
            f"Tags: {', '.join(d.get('RepoTags') or [])}",
        ]
        if labels.get("org.opencontainers.image.source"):
            lines.append(f"Source: {labels['org.opencontainers.image.source']}")
        return fallback_file("image", lines)

    if kind == "volume":
        d = inspect("volume", target)
        res = resolve_from_labels(d.get("Labels") or {})
        if res:
            return res
        r = subprocess.run(["docker", "ps", "-aq"], capture_output=True, text=True)
        for cid in r.stdout.split():
            cd = inspect("container", cid)
            if any(m.get("Name") == d.get("Name") for m in cd.get("Mounts") or []):
                res = resolve_from_labels(container_labels(cd))
                if res:
                    return res
        return fallback_file(d.get("Name", target), [
            "# No local compose file found for this volume.",
            "",
            f"Name: {d.get('Name', '')}",
            f"Driver: {d.get('Driver', '')}",
        ])

    if kind == "network":
        d = inspect("network", target)
        res = resolve_from_labels(d.get("Labels") or {})
        if res:
            return res
        for cid in (d.get("Containers") or {}):
            res = resolve_from_labels(container_labels(inspect("container", cid)))
            if res:
                return res
        return fallback_file(d.get("Name", target), [
            "# No local compose file found for this network.",
            "",
            f"Name: {d.get('Name', '')}",
            f"Driver: {d.get('Driver', '')}",
        ])

    return []


def open_source(kind, target):
    files = resolve_source(kind, target)
    if os.environ.get("LAZYDOCKER_SUMMARY_DRYRUN"):
        for path, name in files:
            print(f"{name}\t{path}")
        return
    paths = [p for p, _ in files]
    names = ", ".join(json.dumps(n) for _, n in files)
    lua = (f"+lua for i, n in ipairs({{{names}}}) do "
           f'vim.fn.settabvar(i, "tabname", n) end; vim.cmd("redrawtabline")')
    os.execvp("nvim", ["nvim", "-p", *paths, lua])


def main():
    if sys.argv[1] == "source":
        open_source(sys.argv[2], sys.argv[3])
        return
    kind, target = sys.argv[1], sys.argv[2]
    d = inspect(kind, target)
    if kind == "container":
        print(container_summary(d))
    elif kind == "image":
        print(image_summary(d, target))
    elif kind == "volume":
        print(volume_summary(d))
    elif kind == "network":
        print(network_summary(d))


if __name__ == "__main__":
    main()
