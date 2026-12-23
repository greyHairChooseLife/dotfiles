import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { spawn } from "node:child_process";
import { existsSync } from "node:fs";
import * as os from "node:os";
import * as path from "node:path";
import { fileURLToPath } from "node:url";

function resolveExtDir(): string {
  const candidates: string[] = [];
  try {
    candidates.push(path.dirname(fileURLToPath(import.meta.url)));
  } catch {}
  const agentDir = process.env.PI_CODING_AGENT_DIR ?? path.join(os.homedir(), ".pi", "agent");
  candidates.push(path.join(agentDir, "extensions", "tool-output-fzf"));
  candidates.push(path.join(process.cwd(), ".pi", "extensions", "tool-output-fzf"));
  for (const dir of candidates) {
    if (existsSync(path.join(dir, "popup.sh"))) return dir;
  }
  return candidates[0] ?? "";
}

function shellQuote(value: string): string {
  return "'" + value.replace(/'/g, "'\\''") + "'";
}

export default function (pi: ExtensionAPI) {
  const extDir = resolveExtDir();
  const popupSh = path.join(extDir, "popup.sh");

  const openBrowser = (ctx: any) => {
    if (!ctx.hasUI) return;
    const sessionFile = ctx.sessionManager.getSessionFile();
    if (!sessionFile || !existsSync(sessionFile)) {
      ctx.ui.notify("No saved session file yet (ephemeral session)", "error");
      return;
    }
    if (!existsSync(popupSh)) {
      ctx.ui.notify(`tool-output-fzf scripts not found at ${extDir}`, "error");
      return;
    }
    if (!process.env.TMUX) {
      ctx.ui.notify(
        `Not inside tmux. Run in a tmux pane: ${popupSh} ${shellQuote(sessionFile)}`,
        "warning",
      );
      return;
    }
    const leafId = ctx.sessionManager.getLeafId() ?? "";
    const command = `${shellQuote(popupSh)} ${shellQuote(sessionFile)} ${shellQuote(leafId)}`;
    const args = ["display-popup", "-E", "-S", "fg=red", "-w", "50%", "-h", "90%", "-y", "#{e|+:#{popup_centre_y},3}", "-x", "R", "-T", " Pi Tool Output "];
    if (process.env.TMUX_PANE) args.push("-t", process.env.TMUX_PANE);
    args.push(command);
    const child = spawn("tmux", args, { stdio: "ignore", detached: true, env: process.env });
    child.on("error", (err) => {
      try {
        ctx.ui.notify(`Failed to launch tmux popup: ${err.message}`, "error");
      } catch {}
    });
    child.unref();
  };

  pi.registerCommand("fzf-output", {
    description: "Browse tool calls/outputs of this session in a tmux popup (fzf + bat + nvim)",
    handler: async (_args, ctx) => openBrowser(ctx),
  });

  pi.registerShortcut("alt+o", {
    description: "Browse tool outputs in tmux popup (fzf)",
    handler: async (ctx) => openBrowser(ctx),
  });
}
