/**
 * One-line tool rows
 *
 * Collapsed view shows one line per tool call:
 *   tool name, core argument, status (ok / error / running), output length.
 * Running calls show elapsed time, and the configured timeout when set.
 * Expanded view (ctrl+o) provides the tool's normal renderers.
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Text, truncateToWidth } from "@earendil-works/pi-tui";
import { homedir } from "node:os";

type Theme = { fg(color: string, text: string): string; bold(text: string): string };

const STATE_KEY = "__oneLineTools";

type LineState = {
	size?: string;
	scheduled?: boolean;
	startedAt?: number;
	interval?: ReturnType<typeof setInterval>;
	baseCall?: unknown;
	baseResult?: unknown;
};

// Text subclass that never wraps: it clips the rendered line to the width.
class OneLine extends Text {
	private lineWidth = -1;
	private lineOut: string[] = [];

	constructor(text: string) {
		super(text, 0, 0);
	}

	setText(text: string): void {
		(Text.prototype as any).setText.call(this, text);
		this.lineWidth = -1;
	}

	invalidate(): void {
		(Text.prototype as any).invalidate.call(this);
		this.lineWidth = -1;
	}

	render(width: number): string[] {
		if (this.lineWidth === width) return this.lineOut;
		const raw = String((this as any).text ?? "").replace(/\t/g, "   ");
		this.lineWidth = width;
		this.lineOut = raw.trim() === "" ? [] : [truncateToWidth(raw, Math.max(1, width))];
		return this.lineOut;
	}
}

// Gives a component the left margin that the default tool Box would add.
class Padded {
	private pad: number;
	private child: any;

	constructor(child: any, pad: number) {
		this.child = child;
		this.pad = Math.max(0, Math.floor(pad));
	}

	invalidate(): void {
		this.child?.invalidate?.();
	}

	handleMouse(event: unknown): unknown {
		return this.child?.handleMouse?.(event);
	}

	render(width: number): string[] {
		const contentWidth = Math.max(1, width - this.pad);
		const lines = (this.child?.render(contentWidth) ?? []) as string[];
		if (this.pad === 0) return lines;
		const margin = " ".repeat(this.pad);
		return lines.map((line) => truncateToWidth(margin + line, width));
	}
}

function shortenPath(path: string): string {
	const home = homedir();
	if (path === home) return "~";
	if (path.startsWith(home + "/")) return "~" + path.slice(home.length);
	return path;
}

function firstLine(text: string): string {
	return (
		text
			.replace(/\r/g, "")
			.split("\n")
			.find((line) => line.trim() !== "")
			?.trim() ?? ""
	);
}

function clip(text: string, max = 64): string {
	const one = text.replace(/\s+/g, " ").trim();
	if (one.length <= max) return one;
	return one.slice(0, max - 1) + "…";
}

function formatDuration(ms: number): string {
	const seconds = ms / 1000;
	if (seconds < 60) return `${seconds.toFixed(1)}s`;
	const totalSeconds = Math.floor(seconds);
	const minutes = Math.floor(totalSeconds / 60);
	const remainder = totalSeconds % 60;
	if (minutes < 60) return `${minutes}m ${remainder}s`;
	return `${Math.floor(minutes / 60)}h ${minutes % 60}m ${remainder}s`;
}

function formatTimeout(seconds: number): string {
	if (seconds < 60) return `${seconds}s`;
	return formatDuration(seconds * 1000);
}

function summarize(toolName: string, args: unknown): string {
	if (!args || typeof args !== "object") return "";
	const a = args as Record<string, any>;
	const rawPath =
		typeof a.path === "string" ? a.path : typeof a.file_path === "string" ? a.file_path : "";
	const path = rawPath ? shortenPath(rawPath) : "";

	if (typeof a.command === "string") return clip(firstLine(a.command));
	if (typeof a.pattern === "string") {
		const pattern = clip(firstLine(a.pattern), 48);
		const shown = toolName.includes("grep") ? `/${pattern}/` : pattern;
		return path && path !== "." ? `${shown} in ${path}` : shown;
	}
	if (typeof a.code === "string") return clip(firstLine(a.code));
	if (typeof a.claim === "string") return clip(a.claim);
	if (Array.isArray(a.queries) && typeof a.queries[0] === "string") return clip(a.queries[0]);
	if (typeof a.query === "string") return clip(a.query);
	if (typeof a.url === "string") return clip(a.url);
	if (Array.isArray(a.urls) && typeof a.urls[0] === "string") {
		const extra = a.urls.length > 1 ? ` +${a.urls.length - 1}` : "";
		return clip(a.urls[0]) + extra;
	}
	if (typeof a.responseId === "string") return clip(a.responseId);
	if (Array.isArray(a.questions) && a.questions[0]?.question) {
		const extra = a.questions.length > 1 ? ` +${a.questions.length - 1}` : "";
		return clip(String(a.questions[0].question)) + extra;
	}
	if (path) return clip(path);
	for (const key of ["uuid", "id", "buffer", "name", "title"]) {
		if (typeof a[key] === "string" && a[key].trim() !== "") return clip(a[key]);
	}
	for (const value of Object.values(a)) {
		if (typeof value === "string" && value.trim() !== "") return clip(value);
	}
	return "";
}

function resultSize(result: unknown): string {
	const blocks = Array.isArray((result as any)?.content) ? (result as any).content : [];
	const text = blocks
		.filter((b: any) => b?.type === "text" && typeof b.text === "string")
		.map((b: any) => b.text)
		.join("\n");
	const body = text.replace(/\n+$/, "");
	const lines = body === "" ? 0 : body.split("\n").length;
	const images = blocks.filter((b: any) => b?.type === "image").length;
	let out = `${lines} ${lines === 1 ? "line" : "lines"}`;
	if (images > 0) out += `, ${images} ${images === 1 ? "image" : "images"}`;
	return out;
}

function renderExpandedCall(toolName: string, args: unknown, theme: Theme): Text {
	const name = theme.fg("toolTitle", theme.bold(toolName));
	if (!args || typeof args !== "object") return new Text(name, 0, 0);
	const entries = Object.entries(args as Record<string, unknown>);
	if (entries.length === 0) return new Text(name, 0, 0);
	const lines = entries.map(([key, value]) => {
		const text = typeof value === "string" ? value : JSON.stringify(value, null, 2) ?? String(value);
		return `  ${key}: ${text.split("\n").join("\n    ")}`;
	});
	return new Text(`${name}\n${theme.fg("muted", lines.join("\n"))}`, 0, 0);
}

function renderExpandedResult(result: unknown, theme: Theme): Text {
	const blocks = Array.isArray((result as any)?.content) ? (result as any).content : [];
	const text = blocks
		.filter((b: any) => b?.type === "text" && typeof b.text === "string")
		.map((b: any) => b.text)
		.join("\n");
	if (text.trim() === "") return new Text("", 0, 0);
	const body = text
		.split("\n")
		.map((line: string) => theme.fg("toolOutput", line))
		.join("\n");
	return new Text(`\n${body}`, 0, 0);
}

export default function (pi: ExtensionAPI) {
	pi.registerToolRenderer((toolName, next) => {
		const base = next() as any;
		const baseCall = base?.renderCall;
		const baseResult = base?.renderResult;

		return {
			...(base ?? {}),
			// Self shell drops the default Box padding, so one-line rows do not
			// have three blank lines between them. Left margin is applied by Padded.
			renderShell: "self",
			renderCall(args: unknown, theme: Theme, context: any) {
				const state = (context.state[STATE_KEY] ??= {}) as LineState;
				const pad = Math.max(0, context.outputPad ?? 0);

				if (context.expanded) {
					stopTimer(state);
					if (typeof baseCall === "function") {
						try {
							const component = baseCall(
								args,
								theme,
								{ ...context, lastComponent: state.baseCall },
							);
							state.baseCall = component;
							return new Padded(component, pad);
						} catch {}
					}
					return new Padded(renderExpandedCall(toolName, args, theme), pad);
				}

				if (context.executionStarted && state.startedAt === undefined) {
					state.startedAt = Date.now();
				}
				if (context.executionStarted && context.isPartial) {
					if (!state.interval) {
						state.interval = setInterval(() => {
							try {
								context.invalidate();
							} catch {}
						}, 1000);
						state.interval.unref?.();
					}
				} else {
					stopTimer(state);
				}

				const name = theme.fg("toolTitle", theme.bold(toolName));
				const arg = summarize(toolName, args);
				const argText = arg ? " " + theme.fg("accent", arg) : "";

				let status: string;
				if (context.isPartial) {
					const parts = ["running"];
					if (state.startedAt !== undefined) {
						parts.push(formatDuration(Date.now() - state.startedAt));
					}
					const timeout = (args as any)?.timeout;
					if (typeof timeout === "number" && timeout > 0) {
						parts.push(`of ${formatTimeout(timeout)}`);
					}
					status = theme.fg("muted", parts.join(" "));
				} else if (context.isError) {
					status = theme.fg("error", "error");
				} else {
					status = theme.fg("success", "ok");
				}

				const size = !context.isPartial && state.size ? " " + theme.fg("muted", state.size) : "";
				return new Padded(new OneLine(`${name}${argText} ${status}${size}`), pad);
			},
			renderResult(result: unknown, options: any, theme: Theme, context: any) {
				const state = (context.state[STATE_KEY] ??= {}) as LineState;
				const pad = Math.max(0, context.outputPad ?? 0);

				if (!options.isPartial) {
					stopTimer(state);
					const size = resultSize(result);
					if (state.size !== size) {
						state.size = size;
						if (!options.expanded && !state.scheduled) {
							state.scheduled = true;
							queueMicrotask(() => {
								state.scheduled = false;
								try {
									context.invalidate();
								} catch {}
							});
						}
					}
				}

				if (options.expanded) {
					if (typeof baseResult === "function") {
						try {
							const component = baseResult(
								result,
								options,
								theme,
								{ ...context, lastComponent: state.baseResult },
							);
							state.baseResult = component;
							return new Padded(component, pad);
						} catch {}
					}
					return new Padded(renderExpandedResult(result, theme), pad);
				}
				return new Text("", 0, 0);
			},
		};
	});
}

function stopTimer(state: LineState): void {
	if (state.interval) {
		clearInterval(state.interval);
		state.interval = undefined;
	}
}
