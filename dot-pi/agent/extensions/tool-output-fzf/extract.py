#!/usr/bin/env python3
"""Extract tool call/result pairs from a Pi session JSONL file into a cache dir.

Cache layout:
  ${XDG_CACHE_HOME:-~/.cache}/pi-tool-output/
    current.json                      pointer for the nvim snacks source
    <session-key>/
      leaves/<leaf-id>/
        manifest.jsonl                one JSON item per tool call (for nvim)
        index.tsv                     fzf input lines
        build.json                    fingerprint of the build
        001_bash__ls_la_in.json       arguments, pretty JSON
        001_bash__ls_la_out.log       result text

Prints the leaf dir path on stdout. Rebuild is skipped when the fingerprint
(session size, mtime, leaf id) still matches.
"""

import argparse
import hashlib
import json
import os
import re
import shutil
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

MAX_OUTPUT_BYTES = 4_000_000
PRUNE_AFTER_DAYS = 30
HOME = str(Path.home())


def cache_root() -> Path:
    base = os.environ.get("XDG_CACHE_HOME") or str(Path.home() / ".cache")
    return Path(base) / "pi-tool-output"


def session_key(session_path: Path) -> str:
    stem = session_path.stem
    session_id = stem.rsplit("_", 1)[-1] if "_" in stem else stem
    session_id = re.sub(r"[^A-Za-z0-9_.-]+", "-", session_id)
    digest = hashlib.sha1(str(session_path.resolve()).encode()).hexdigest()[:8]
    return f"{session_id}-{digest}"


def flatten(text: str, limit: int) -> str:
    flat = re.sub(r"\s+", " ", text or "").strip()
    if len(flat) > limit:
        flat = flat[:limit].rstrip() + "…"
    return flat


def slugify(text: str, limit: int = 48) -> str:
    text = (text or "").strip()
    if text.startswith(HOME + "/"):
        text = text[len(HOME) + 1:]
    slug = re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_")
    slug = re.sub(r"_+", "_", slug)
    if slug.startswith("home_" + HOME.strip("/").replace("/", "_") + "_"):
        slug = slug[len("home_" + HOME.strip("/").replace("/", "_") + "_"):]
    slug = slug[:limit].strip("_")
    return slug or "toolcall"


SALIENT_KEYS = {
    "read": ["path", "file_path"],
    "write": ["path", "file_path"],
    "edit": ["path", "file_path"],
    "bash": ["command"],
    "grep": ["pattern", "query", "path"],
    "ffgrep": ["pattern", "query", "path"],
    "search": ["pattern", "query", "path"],
    "find": ["pattern", "path"],
    "fffind": ["pattern", "path"],
    "ls": ["path"],
    "web_search": ["query"],
    "fetch_content": ["url"],
    "ask_user_question": ["question"],
}


def salient_value(tool: str, args) -> str:
    if not isinstance(args, dict):
        return ""
    for key in SALIENT_KEYS.get(tool, []):
        # web_search/fetch_content carry their main input in a list field
        if key == "query" and isinstance(args.get("queries"), list) and args["queries"]:
            return str(args["queries"][0])
        if key == "url" and isinstance(args.get("urls"), list) and args["urls"]:
            return str(args["urls"][0])
        val = args.get(key)
        if isinstance(val, str) and val.strip():
            return val
        if isinstance(val, list) and val and isinstance(val[0], str):
            return val[0]
    if tool == "ask_user_question" and isinstance(args.get("questions"), list) and args["questions"]:
        first = args["questions"][0]
        if isinstance(first, dict):
            return str(first.get("question") or first.get("header") or "")
        return str(first)
    for val in args.values():
        if isinstance(val, str) and val.strip():
            return val
        if isinstance(val, list) and val and isinstance(val[0], str):
            return val[0]
    return ""


def output_ext(tool: str, args) -> str:
    def ext_of(path_val):
        if not isinstance(path_val, str):
            return ""
        name = path_val.rstrip("/").rsplit("/", 1)[-1]
        if "." in name:
            ext = name.rsplit(".", 1)[-1].lower()
            ext = re.sub(r"[^a-z0-9]", "", ext)
            return ext[:10]
        return ""

    path_val = args.get("path") if isinstance(args, dict) else None
    if tool == "edit":
        return "diff"
    if tool in ("read", "write"):
        return ext_of(path_val) or "txt"
    if tool == "bash":
        return "log"
    return "txt"


def result_text(content) -> str:
    parts = []
    for block in content or []:
        if not isinstance(block, dict):
            continue
        if block.get("type") == "text":
            parts.append(block.get("text") or "")
        elif block.get("type") == "image":
            mime = block.get("mimeType") or block.get("media_type") or "?"
            data = block.get("data") or ""
            approx = (len(data) * 3) // 4 if isinstance(data, str) else 0
            parts.append(f"[image: {mime}, {approx} bytes; not rendered in text cache]")
        else:
            parts.append(f"[{block.get('type') or 'block'} block]")
    return "\n".join(parts)


def load_entries(session_path: Path):
    entries = []
    with open(session_path, encoding="utf-8", errors="ignore") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                entries.append(json.loads(line))
            except json.JSONDecodeError:
                continue  # tolerate a partial trailing line while pi is writing
    return entries


def branch_entries(entries, leaf_id):
    by_id = {e["id"]: e for e in entries if isinstance(e.get("id"), str)}
    if not by_id:
        return []
    leaf = by_id.get(leaf_id) if leaf_id else None
    if leaf is None:
        if leaf_id:
            print(f"warning: leaf {leaf_id} not found, using last entry", file=sys.stderr)
        leaf = entries[-1]
    chain = []
    seen = set()
    cur = leaf
    while cur is not None and cur.get("id") not in seen:
        seen.add(cur.get("id"))
        chain.append(cur)
        parent_id = cur.get("parentId")
        cur = by_id.get(parent_id) if parent_id else None
    chain.reverse()
    return chain


def prune_old_sessions(root: Path, keep: Path) -> None:
    cutoff = time.time() - PRUNE_AFTER_DAYS * 86400
    try:
        children = list(root.iterdir())
    except OSError:
        return
    for child in children:
        if child == keep or not child.is_dir():
            continue
        try:
            if child.stat().st_mtime < cutoff:
                shutil.rmtree(child, ignore_errors=True)
        except OSError:
            continue


def write_current(root: Path, session_path: Path, key: str, leaf_id: str, leaf_dir: Path) -> None:
    payload = {
        "sessionFile": str(session_path),
        "sessionKey": key,
        "leafId": leaf_id,
        "leafDir": str(leaf_dir),
        "manifest": str(leaf_dir / "manifest.jsonl"),
        "updatedAt": datetime.now(timezone.utc).isoformat(),
    }
    tmp = root / "current.json.tmp"
    tmp.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(root / "current.json")


FORMAT_VERSION = 3  # bump to invalidate older leaf caches


def fingerprint(session_path: Path, leaf_id: str) -> dict:
    st = session_path.stat()
    return {
        "format": FORMAT_VERSION,
        "sessionFile": str(session_path.resolve()),
        "sessionSize": st.st_size,
        "sessionMtimeNs": st.st_mtime_ns,
        "leafId": leaf_id,
    }


def build(session_path: Path, leaf_id: str) -> Path:
    root = cache_root()
    root.mkdir(parents=True, exist_ok=True, mode=0o700)
    key = session_key(session_path)
    session_dir = root / key
    leaf_dir = session_dir / "leaves" / (leaf_id or "latest")
    fp = fingerprint(session_path, leaf_id)
    build_file = leaf_dir / "build.json"

    if build_file.is_file() and (leaf_dir / "manifest.jsonl").is_file() and (leaf_dir / "index.tsv").is_file():
        try:
            prev = json.loads(build_file.read_text(encoding="utf-8"))
            if prev == fp:
                write_current(root, session_path, key, leaf_id, leaf_dir)
                return leaf_dir
        except (OSError, json.JSONDecodeError):
            pass

    prune_old_sessions(root, session_dir)
    leaf_dir.mkdir(parents=True, exist_ok=True, mode=0o700)

    entries = load_entries(session_path)
    branch = branch_entries(entries, leaf_id)
    resolved_leaf = ""
    if branch:
        resolved_leaf = branch[-1].get("id") or leaf_id
    if leaf_id and resolved_leaf != leaf_id:
        # leaf fell back to the last entry; cache under the resolved leaf
        leaf_dir = session_dir / "leaves" / (resolved_leaf or "latest")
        leaf_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
        fp = fingerprint(session_path, resolved_leaf)

    calls = []
    results = {}
    for entry in branch:
        msg = entry.get("message")
        if not isinstance(msg, dict):
            continue
        if msg.get("role") == "assistant":
            for block in msg.get("content") or []:
                if isinstance(block, dict) and block.get("type") == "toolCall":
                    calls.append({
                        "id": block.get("id") or "",
                        "name": block.get("name") or "?",
                        "arguments": block.get("arguments") or {},
                        "entryId": entry.get("id"),
                    })
        elif msg.get("role") == "toolResult":
            results[msg.get("toolCallId")] = (entry, msg)

    width = max(3, len(str(len(calls))))
    for stale_pattern in ("*_in.*", "*_out.*", ".errors-only"):
        for stale in leaf_dir.glob(stale_pattern):
            stale.unlink(missing_ok=True)
    manifest_lines = []
    index_lines = []
    for idx, call in enumerate(calls, start=1):
        seq = f"{idx:0{width}d}"
        tool = call["name"]
        args = call["arguments"]
        slug = slugify(salient_value(tool, args))
        ext = output_ext(tool, args)
        if tool == "bash" and isinstance(args, dict) and isinstance(args.get("command"), str):
            in_name = f"{seq}_{tool}__{slug}_in.sh"
            in_text = args["command"]
            if args.get("timeout"):
                in_text = f"# timeout: {args['timeout']}\n" + in_text
            if not in_text.endswith("\n"):
                in_text += "\n"
        else:
            in_name = f"{seq}_{tool}__{slug}_in.json"
            in_text = json.dumps(args, ensure_ascii=False, indent=2) + "\n"
        out_name = f"{seq}_{tool}__{slug}_out.{ext}"

        result = results.get(call["id"])
        if result is None:
            status = "PENDING"
            is_error = None
            text = "[no result yet: call is pending or was blocked]\n"
            details = None
            ts = ""
            duration_ms = None
        else:
            entry, msg = result
            is_error = bool(msg.get("isError"))
            status = "ERR" if is_error else "OK"
            text = result_text(msg.get("content"))
            details = msg.get("details")
            ts = entry.get("timestamp") or ""
            duration_ms = msg.get("durationMs")

        encoded = text.encode("utf-8", errors="ignore")
        truncated_cache = False
        if len(encoded) > MAX_OUTPUT_BYTES:
            text = encoded[:MAX_OUTPUT_BYTES].decode("utf-8", errors="ignore") + \
                "\n[cache truncated: full text remains in the session file]\n"
            truncated_cache = True

        (leaf_dir / in_name).write_text(in_text, encoding="utf-8")
        (leaf_dir / out_name).write_text(text, encoding="utf-8")

        if isinstance(details, (dict, list)) and len(json.dumps(details, ensure_ascii=False)) > 3000:
            details = None
            details_omitted = True
        else:
            details_omitted = False

        item = {
            "seq": seq,
            "toolCallId": call["id"],
            "tool": tool,
            "status": status,
            "isError": is_error,
            "time": ts,
            "durationMs": duration_ms,
            "chars": len(text),
            "argsSummary": flatten(salient_value(tool, args), 72),
            "excerpt": flatten(text, 100),
            "input": in_name,
            "output": out_name,
            "details": details,
            "detailsOmitted": details_omitted,
            "cacheTruncated": truncated_cache,
            "hasResult": result is not None,
        }
        manifest_lines.append(json.dumps(item, ensure_ascii=False, separators=(",", ":")))
        color = {"OK": "32", "ERR": "31", "PENDING": "33"}.get(status, "0")
        status_disp = f"\x1b[{color}m{status}\x1b[0m"
        time_disp = (ts[5:16].replace("T", " ") if len(ts) >= 16 else "")
        args_disp = f"\x1b[38;5;245m{item['argsSummary']}\x1b[0m"
        excerpt_disp = f"\x1b[38;5;240m{item['excerpt']}\x1b[0m"
        index_lines.append("\t".join([
            seq, status_disp, tool, time_disp,
            args_disp, excerpt_disp, str(item["chars"]),
        ]))

    (leaf_dir / "manifest.jsonl").write_text(
        "".join(line + "\n" for line in manifest_lines), encoding="utf-8")
    (leaf_dir / "index.tsv").write_text(
        "".join(line + "\n" for line in index_lines), encoding="utf-8")
    build_file.write_text(json.dumps(fp, ensure_ascii=False, indent=2), encoding="utf-8")
    write_current(root, session_path, key, resolved_leaf or leaf_id, leaf_dir)
    return leaf_dir


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--session", required=True, help="path to session .jsonl file")
    parser.add_argument("--leaf", default="", help="leaf entry id (defaults to last entry)")
    args = parser.parse_args()

    session_path = Path(args.session)
    if not session_path.is_file():
        print(f"session file not found: {session_path}", file=sys.stderr)
        return 1
    leaf_dir = build(session_path, args.leaf)
    print(leaf_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())
