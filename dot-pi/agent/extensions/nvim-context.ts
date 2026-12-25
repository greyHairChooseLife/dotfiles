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

const NvimReadTabParams = Type.Object({
  tab: Type.Number({ description: "Neovim tabpage id from the #tab reference" }),
});

const NvimReadDiagnosticsParams = Type.Object({
  buffer: Type.Number({ description: "Neovim buffer number from the #buffer reference" }),
  start_line: Type.Optional(
    Type.Number({ description: "1-indexed start line, inclusive. Omit for diagnostics on the whole buffer." }),
  ),
  end_line: Type.Optional(
    Type.Number({
      description: "1-indexed end line, inclusive. Omit for diagnostics on the whole buffer or a single line.",
    }),
  ),
});

type BufferSection = {
  header: string;
  body: string;
  buffer: number;
  path: string;
  absPath: string;
  total: number | undefined;
};

async function fetchBufferSection(
  server: string,
  buf: number,
  start: number | undefined,
  end: number | undefined,
  signal?: AbortSignal,
): Promise<BufferSection> {
  const [name, totalStr] = await Promise.all([
    remoteExpr(server, `bufname(${buf})`, signal),
    remoteExpr(server, `len(getbufline(${buf}, 1, '$'))`, signal),
  ]);
  const parsed = Number.parseInt(totalStr.trim(), 10);
  const total = Number.isFinite(parsed) ? parsed : undefined;
  const absPath = name ? await remoteExpr(server, `fnamemodify(bufname(${buf}), ':p')`, signal) : "";
  const whole = start === undefined;
  const expr = whole
    ? `join(getbufline(${buf}, 1, '$'), "\n")`
    : `join(getbufline(${buf}, ${start}, ${end}), "\n")`;
  const text = await remoteExpr(server, expr, signal);
  const where = name || (absPath ? absPath : "(unnamed buffer)");
  const label = whole ? `#buffer${buf}` : `#buffer${buf}:${start}-${end}`;
  const header = whole
    ? `${label} (${where}, ${total ?? "?"} lines):`
    : `${label} (${where}, lines ${start}-${end}${total !== undefined ? ` of ${total}` : ""}):`;
  const body = text === "" ? "(empty: buffer is empty or range is beyond EOF)" : text;
  return { header, body, buffer: buf, path: name, absPath, total };
}

type NvimDiagnostic = {
  lnum?: unknown;
  end_lnum?: unknown;
  col?: unknown;
  severity?: unknown;
  message?: unknown;
  source?: unknown;
  code?: unknown;
};

const SEVERITY_LABELS: Record<number, string> = { 1: "ERROR", 2: "WARN", 3: "INFO", 4: "HINT" };

function diagNum(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ? value : 0;
}

// vim.diagnostic uses 0-indexed lnum/col; display them 1-indexed like the editor.
function formatDiagnostic(diag: NvimDiagnostic): string {
  const severity =
    typeof diag.severity === "number" ? (SEVERITY_LABELS[diag.severity] ?? String(diag.severity)) : "UNKNOWN";
  const source = typeof diag.source === "string" && diag.source !== "" ? ` (${diag.source})` : "";
  const code =
    diag.code !== undefined && diag.code !== null && diag.code !== "" ? ` [${String(diag.code)}]` : "";
  const message = typeof diag.message === "string" ? diag.message : String(diag.message ?? "");
  return `[${diagNum(diag.lnum) + 1}:${diagNum(diag.col) + 1}] ${severity}${source}${code}: ${message}`;
}

async function fetchDiagnosticsSection(
  server: string,
  buf: number,
  start: number | undefined,
  end: number | undefined,
  signal?: AbortSignal,
): Promise<{ header: string; body: string; count: number; path: string; absPath: string }> {
  const [name, absPath] = await Promise.all([
    remoteExpr(server, `bufname(${buf})`, signal),
    remoteExpr(server, `fnamemodify(bufname(${buf}), ':p')`, signal),
  ]);
  // Diagnostics are a Lua table; go through vim.json.encode so --remote-expr
  // returns plain JSON text instead of a printed table.
  const raw = await remoteExpr(server, `luaeval('vim.json.encode(vim.diagnostic.get(_A))', ${buf})`, signal);
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    throw new Error(`Could not parse diagnostics for buffer ${buf}.`);
  }
  if (!Array.isArray(parsed)) throw new Error(`Could not list diagnostics for buffer ${buf}.`);

  const diagnostics = parsed.filter(
    (d): d is NvimDiagnostic => typeof d === "object" && d !== null,
  );
  const inRange = (d: NvimDiagnostic): boolean => {
    if (start === undefined || end === undefined) return true;
    const diagStart = diagNum(d.lnum) + 1;
    const diagEnd = typeof d.end_lnum === "number" ? d.end_lnum + 1 : diagStart;
    return diagEnd >= start && diagStart <= end;
  };
  const selected = diagnostics
    .filter(inRange)
    .sort(
      (a, b) =>
        diagNum(a.lnum) - diagNum(b.lnum) || diagNum(a.col) - diagNum(b.col) || diagNum(a.severity) - diagNum(b.severity),
    );

  const where = name || (absPath ? absPath : "(unnamed buffer)");
  const whole = start === undefined;
  const rangeLabel = whole ? "" : start === end ? `:${start}` : `:${start}-${end}`;
  const whereRange = whole
    ? "whole buffer"
    : start === end
      ? `line ${start}`
      : `lines ${start}-${end}`;
  const header = `#diagnostics${buf}${rangeLabel} (${where}, ${whereRange}):`;
  const body =
    selected.length === 0
      ? whole
        ? "(no diagnostics in buffer)"
        : `(no diagnostics on ${whereRange})`
      : selected.map(formatDiagnostic).join("\n");
  return { header, body, count: selected.length, path: name, absPath };
}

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

        const section = await fetchBufferSection(server, buf, start, end, signal);
        const whole = start === undefined;

        return {
          content: [{ type: "text" as const, text: `${section.header}\n${section.body}` }],
          details: {
            buffer: buf,
            path: section.path,
            absPath: section.absPath,
            start_line: whole ? 1 : start,
            end_line: whole ? section.total : end,
            total_lines: section.total,
          },
        };
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        return fail(`Failed to read buffer ${buf} via nvim --server: ${msg}`);
      }
    },
  });

  pi.registerTool({
    name: "nvim_read_tab",
    label: "Neovim tab",
    description:
      "Read every normal or help buffer shown in a Neovim tabpage, including unnamed buffers. Use when the user prompt contains a #tab{id} reference. Skips terminal and other special buffers; use nvim_read_buffer for a specific special buffer.",
    promptSnippet: "nvim_read_tab: read all normal/help buffers in a Neovim tab by tabpage id",
    parameters: NvimReadTabParams,
    async execute(_toolCallId, params, signal, _onUpdate, _ctx) {
      const fail = (text: string) => ({
        content: [{ type: "text" as const, text }],
        details: {},
        isError: true,
      });

      const tab = (params as { tab?: unknown }).tab;
      if (!isPositiveInt(tab)) return fail(`Invalid tab id: ${String(tab)}`);

      try {
        // --remote-expr prints booleans as true/false (unlike bufexists, which prints 1/0).
        const valid = await remoteExpr(server, `nvim_tabpage_is_valid(${tab})`, signal);
        if (valid.trim() !== "true") return fail(`Tab ${tab} does not exist.`);

        // string() so --remote-expr prints a list literal like [2, 1], not "table: 0x...".
        const winsRaw = await remoteExpr(
          server,
          `string(map(nvim_tabpage_list_wins(${tab}), 'nvim_win_get_buf(v:val)'))`,
          signal,
        );
        let wins: unknown;
        try {
          wins = JSON.parse(winsRaw);
        } catch {
          return fail(`Could not list windows of tab ${tab}.`);
        }
        if (!Array.isArray(wins)) return fail(`Could not list windows of tab ${tab}.`);

        const seen = new Set<number>();
        const sections: string[] = [];
        const buffers: number[] = [];
        for (const w of wins) {
          if (typeof w !== "number" || !Number.isInteger(w)) continue;
          const buf = w;
          if (seen.has(buf)) continue;
          seen.add(buf);
          const buftype = await remoteExpr(server, `getbufvar(${buf}, '&buftype')`, signal);
          if (buftype !== "" && buftype !== "help") continue;
          const exists = await remoteExpr(server, `bufexists(${buf})`, signal);
          if (exists.trim() !== "1") continue;
          const section = await fetchBufferSection(server, buf, undefined, undefined, signal);
          sections.push(`${section.header}\n${section.body}`);
          buffers.push(buf);
        }

        if (sections.length === 0) return fail(`Tab ${tab} has no normal or help buffers.`);
        return {
          content: [
            { type: "text" as const, text: `#tab${tab} (${buffers.length} buffers):\n\n${sections.join("\n\n")}` },
          ],
          details: { tab, buffers },
        };
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        return fail(`Failed to read tab ${tab} via nvim --server: ${msg}`);
      }
    },
  });

  pi.registerTool({
    name: "nvim_read_diagnostics",
    label: "Neovim diagnostics",
    description:
      "Read LSP diagnostics (vim.diagnostic) for a Neovim buffer, optionally limited to a 1-indexed line range. Use when the prompt asks about LSP diagnostics, errors, or warnings on the selected lines from a #buffer reference. Diagnostics come from the LSP clients attached in the running Neovim session; never guess them from the code alone.",
    promptSnippet: "nvim_read_diagnostics: read LSP diagnostics for a Neovim buffer or line range",
    parameters: NvimReadDiagnosticsParams,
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

        const section = await fetchDiagnosticsSection(server, buf, start, end, signal);
        return {
          content: [{ type: "text" as const, text: `${section.header}\n${section.body}` }],
          details: {
            buffer: buf,
            path: section.path,
            absPath: section.absPath,
            start_line: start,
            end_line: end,
            count: section.count,
          },
        };
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        return fail(`Failed to read diagnostics via nvim --server: ${msg}`);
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
        "Buffer references look like #buffer42 (whole buffer), #buffer42:10 (single line), or #buffer42:10-20 (line range, 1-indexed, inclusive), and work for any buffer type (file, help, diff, terminal). #tab7 means every normal or help buffer shown in tab 7, including unnamed ones. The agent keys add #buffer or #tab references to the prompt.",
        "When the prompt contains a #buffer reference, call the nvim_read_buffer tool with the parsed buffer number and line range. When it contains a #tab reference, call the nvim_read_tab tool with the tabpage id. Never guess buffer contents.",
        "When the prompt asks about LSP diagnostics, errors, or warnings, also call the nvim_read_diagnostics tool with the same buffer number and line range as the #buffer reference (omit the range when the reference has none) and explain only those diagnostics concisely. If it reports no diagnostics, say so instead of guessing.",
        "Prefer the tool result over the file on disk; the buffer may have unsaved changes. Use the path from the tool result with read/edit only for wider context.",
      ].join("\n"),
    };
  });
}
