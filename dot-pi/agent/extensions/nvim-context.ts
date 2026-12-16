import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { Type } from "@earendil-works/pi-ai";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const execFileAsync = promisify(execFile);

function getServer(): string | undefined {
  return process.env.PI_NVIM_SERVER || process.env.NVIM;
}

// nvim --server prints the expr result plus one trailing newline.
async function remoteExpr(server: string, expr: string, signal?: AbortSignal): Promise<string> {
  const { stdout } = await execFileAsync(
    "nvim",
    ["--server", server, "--remote-expr", expr],
    { signal },
  );
  return stdout.replace(/\r?\n$/, "");
}

function isPositiveInt(n: unknown): n is number {
  return typeof n === "number" && Number.isInteger(n) && n > 0;
}

const NvimReadBufferParams = Type.Object({
  buffer: Type.Number({ description: "Neovim buffer number from the #buffer reference" }),
  start_line: Type.Optional(
    Type.Number({ description: "1-indexed start line, inclusive. Omit for whole buffer." }),
  ),
  end_line: Type.Optional(
    Type.Number({ description: "1-indexed end line, inclusive. Omit for whole buffer or single line." }),
  ),
});

export default function (pi: ExtensionAPI) {
  // Single guard for the whole extension: outside a Neovim session
  // (:terminal sets NVIM; PI_NVIM_SERVER overrides) neither the tool nor
  // the prompt section is registered at all.
  const server = getServer();
  if (!server) return;

  pi.registerTool({
    name: "nvim_read_buffer",
    label: "Neovim buffer",
    description:
      "Read lines from a Neovim buffer by buffer number. Use when the user prompt contains #buffer{nr}, #buffer{nr}:{line}, or #buffer{nr}:{start}-{end}. Prefer this over the file on disk; the buffer may have unsaved changes.",
    promptSnippet: "nvim_read_buffer: read Neovim buffer lines by buffer number",
    parameters: NvimReadBufferParams,
    async execute(_toolCallId, params, signal, _onUpdate, _ctx) {
      const fail = (text: string) => ({
        content: [{ type: "text" as const, text }],
        details: {},
        isError: true,
      });

      const buf = (params as { buffer?: unknown }).buffer;
      if (!isPositiveInt(buf)) return fail(`Invalid buffer number: ${String(buf)}`);
      let start = (params as { start_line?: unknown }).start_line;
      let end = (params as { end_line?: unknown }).end_line;
      if (start !== undefined && !isPositiveInt(start)) return fail(`Invalid start_line: ${String(start)}`);
      if (end !== undefined && !isPositiveInt(end)) return fail(`Invalid end_line: ${String(end)}`);
      if (start === undefined) start = end;
      if (end === undefined) end = start;
      if (start !== undefined && end !== undefined && start > end) [start, end] = [end, start];

      try {
        const exists = await remoteExpr(server, `bufexists(${buf})`, signal);
        if (exists.trim() !== "1") return fail(`Buffer ${buf} does not exist.`);

        const [name, totalStr] = await Promise.all([
          remoteExpr(server, `bufname(${buf})`, signal),
          remoteExpr(server, `len(getbufline(${buf}, 1, '$'))`, signal),
        ]);
        const total = Number.parseInt(totalStr.trim(), 10);
        const absPath = name ? await remoteExpr(server, `fnamemodify(bufname(${buf}), ':p')`, signal) : "";

        const whole = start === undefined;
        const expr = whole
          ? `join(getbufline(${buf}, 1, '$'), "\n")`
          : `join(getbufline(${buf}, ${start}, ${end}), "\n")`;
        const text = await remoteExpr(server, expr, signal);

        const where = name || (absPath ? absPath : "(unnamed buffer)");
        const label = whole ? `#buffer${buf}` : `#buffer${buf}:${start}-${end}`;
        const header = whole
          ? `${label} (${where}, ${Number.isFinite(total) ? total : "?"} lines):`
          : `${label} (${where}, lines ${start}-${end}${Number.isFinite(total) ? ` of ${total}` : ""}):`;
        const body = text === "" ? "(empty: buffer is empty or range is beyond EOF)" : text;

        return {
          content: [{ type: "text" as const, text: `${header}\n${body}` }],
          details: {
            buffer: buf,
            path: name,
            absPath,
            start_line: whole ? 1 : start,
            end_line: whole ? (Number.isFinite(total) ? total : undefined) : end,
            total_lines: Number.isFinite(total) ? total : undefined,
          },
        };
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        return fail(`Failed to read buffer ${buf} via nvim --server: ${msg}`);
      }
    },
  });

  pi.on("before_agent_start", async (event) => {
    // Key becomes the <nvim_session> tag; value is inner text only.
    event.systemPromptOptions.sections = {
      ...event.systemPromptOptions.sections,
      nvim_session: [
        "Running inside the Neovim integrated terminal.",
        `Neovim server: ${server}`,
        "Buffer references look like #buffer42 (whole buffer), #buffer42:10 (single line), or #buffer42:10-20 (line range, 1-indexed, inclusive). The ,r keybind copies such a reference to the clipboard.",
        "When the prompt contains a #buffer reference, call the nvim_read_buffer tool with the parsed buffer number and line range. Never guess buffer contents.",
        "Prefer the tool result over the file on disk; the buffer may have unsaved changes. Use the path from the tool result with read/edit only for wider context.",
      ].join("\n"),
    };
  });
}
