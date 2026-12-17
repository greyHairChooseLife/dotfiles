import type { ExtensionAPI, ExtensionContext, SlashCommandInfo } from "@earendil-works/pi-coding-agent";
import { fuzzyFilter, Input, matchesKey, mixColors, rgbColor, truncateToWidth, visibleWidth } from "@earendil-works/pi-tui";
import { readFileSync } from "node:fs";

// Prompt template picker: browse all prompt templates (project first, then
// global) with fuzzy filtering and a body preview, without remembering names.

export interface PromptEntry {
	name: string;
	description?: string;
	scope: string;
	path: string;
}

export interface ParsedPrompt {
	description?: string;
	argumentHint?: string;
	body: string;
}

export type SendMode = "immediate" | "insertCommand" | "insertBody";

const MODES: Array<{ id: SendMode; label: string }> = [
	{ id: "immediate", label: "send now" },
	{ id: "insertCommand", label: "insert /name" },
	{ id: "insertBody", label: "insert expanded body" },
];

const MAX_VISIBLE = 8;
const PREVIEW_BODY_LINES = 6;
const PANEL_MAX_WIDTH = 100;
const PREVIEW_MAX_CONTENT_LINES = 12;

function scopeRank(scope: string): number {
	if (scope === "project") return 0;
	if (scope === "user") return 1;
	return 2;
}

export function scopeLabel(scope: string): string {
	if (scope === "project") return "local";
	if (scope === "user") return "global";
	return scope;
}

export function toPromptEntries(commands: SlashCommandInfo[]): PromptEntry[] {
	return commands
		.filter((c) => c.source === "prompt")
		.map((c) => ({
			name: c.name,
			description: c.description,
			scope: c.sourceInfo?.scope ?? "user",
			path: c.sourceInfo?.path ?? "",
		}))
		.sort((a, b) => scopeRank(a.scope) - scopeRank(b.scope) || a.name.localeCompare(b.name));
}

export function filterPrompts(entries: PromptEntry[], query: string): PromptEntry[] {
	if (!query.trim()) return entries;
	// Penalty demotes global prompts so project prompts win ties, while a
	// strong name/description match can still outrank a weak local one.
	const matched = fuzzyFilter(
		entries,
		query,
		(e) => `${e.name} ${e.description ?? ""} ${e.scope} ${scopeLabel(e.scope)}`,
		(e) => (e.scope === "project" ? 0 : 12),
	);
	// Regroup by scope (project first) while keeping fuzzy order within a group.
	return matched
		.map((item, index) => ({ item, index }))
		.sort((a, b) => scopeRank(a.item.scope) - scopeRank(b.item.scope) || a.index - b.index)
		.map(({ item }) => item);
}

function unquote(value: string): string {
	const v = value.trim();
	if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) {
		return v.slice(1, -1);
	}
	return v;
}

export function parsePromptFile(content: string): ParsedPrompt {
	const lines = content.split("\n");
	if (lines[0]?.trim() !== "---") {
		return { body: content.replace(/^\n+/, "") };
	}
	let end = -1;
	for (let i = 1; i < lines.length; i++) {
		if (lines[i]?.trim() === "---") {
			end = i;
			break;
		}
	}
	if (end === -1) return { body: content };

	const parsed: ParsedPrompt = { body: lines.slice(end + 1).join("\n").replace(/^\n+/, "") };
	for (let i = 1; i < end; i++) {
		const line = lines[i] ?? "";
		const colon = line.indexOf(":");
		if (colon === -1) continue;
		const key = line.slice(0, colon).trim();
		const value = unquote(line.slice(colon + 1));
		if (key === "description") parsed.description = value;
		else if (key === "argument-hint") parsed.argumentHint = value;
	}
	return parsed;
}

// Expand template substitutions for the no-argument case: positionals are
// empty, so ${N:-default} / ${@:-default} yield their default. Defaults are
// kept literal (e.g. ${1:-$session_name} stays "$session_name").
export function expandTemplate(body: string): string {
	const expandExpr = (expr: string): string => {
		const withDefault = expr.match(/^(\d+|@):-([\s\S]*)$/);
		if (withDefault) return withDefault[2] ?? "";
		if (/^\d+$/.test(expr) || expr === "@") return "";
		if (/^@:\d+(:\d+)?$/.test(expr)) return "";
		return `\${${expr}}`;
	};

	let out = "";
	let i = 0;
	while (i < body.length) {
		if (body[i] !== "$") {
			out += body[i];
			i++;
			continue;
		}
		if (body[i + 1] === "{") {
			const close = body.indexOf("}", i + 2);
			if (close === -1) {
				out += body.slice(i);
				break;
			}
			out += expandExpr(body.slice(i + 2, close));
			i = close + 1;
			continue;
		}
		const single = body[i + 1];
		if (single && /[1-9@]/.test(single)) {
			i += 2;
			continue;
		}
		out += body[i];
		i++;
	}
	return out;
}

// Word-wrap one plain-text line to a visible width. Breaks at spaces when
// possible and hard-breaks long words (paths, URLs) so the result always fits.
export function wrapLine(text: string, width: number): string[] {
	if (width <= 0) return [text];
	if (text === "") return [""];
	const expanded = text.replace(/\t/g, "  ");
	const lines: string[] = [];
	let cur = "";
	const takeByWidth = (word: string, avail: number): string => {
		let taken = "";
		let takenW = 0;
		for (const ch of word) {
			const w = visibleWidth(ch);
			if (takenW + w > avail && taken) break;
			taken += ch;
			takenW += w;
			if (takenW >= avail) break;
		}
		return taken;
	};
	for (const token of expanded.match(/[^ ]+| +/g) ?? []) {
		if (token.startsWith(" ")) {
			if (visibleWidth(cur) + token.length <= width) {
				cur += token;
			} else if (cur.trim()) {
				lines.push(cur.replace(/ +$/, ""));
				cur = "";
			}
			continue;
		}
		let word = token;
		if (visibleWidth(cur) + visibleWidth(word) > width && cur.trim()) {
			lines.push(cur.replace(/ +$/, ""));
			cur = "";
		}
		while (visibleWidth(cur) + visibleWidth(word) > width) {
			const avail = width - visibleWidth(cur);
			const chunk = takeByWidth(word, Math.max(1, avail));
			lines.push(cur + chunk);
			word = word.slice(chunk.length);
			cur = "";
		}
		cur += word;
	}
	if (cur || lines.length === 0) lines.push(cur);
	return lines;
}

export type PreviewSegmentStyle = "accent" | "dim" | "muted" | "strong";

export interface PreviewSegment {
	text: string;
	style: PreviewSegmentStyle;
}

export function buildPreviewSegments(entry: PromptEntry, parsed: ParsedPrompt, innerWidth: number): PreviewSegment[] {
	const segments: PreviewSegment[] = [];
	const pushWrapped = (text: string, style: PreviewSegmentStyle): boolean => {
		for (const wrapped of wrapLine(text, innerWidth)) {
			segments.push({ text: wrapped, style });
			if (segments.length >= PREVIEW_MAX_CONTENT_LINES) return true;
		}
		return false;
	};
	const description = parsed.description?.trim() || entry.description?.trim() || "";
	let truncated = false;
	if (description) {
		if (pushWrapped(description, "strong")) truncated = true;
		else segments.push({ text: "", style: "dim" });
	}
	const body = parsed.body.trim();
	if (!body) {
		if (!description) segments.push({ text: "(empty)", style: "dim" });
		if (truncated) segments.push({ text: "...", style: "dim" });
		return segments.slice(0, PREVIEW_MAX_CONTENT_LINES + 1);
	}
	const bodyLines = body.split("\n");
	if (bodyLines.length > PREVIEW_BODY_LINES) truncated = true;
	for (const line of bodyLines.slice(0, PREVIEW_BODY_LINES)) {
		if (pushWrapped(line, "muted")) {
			truncated = true;
			break;
		}
	}
	if (truncated) segments.push({ text: "...", style: "dim" });
	return segments.slice(0, PREVIEW_MAX_CONTENT_LINES + 1);
}

const previewCache = new Map<string, ParsedPrompt>();

function loadPrompt(path: string): ParsedPrompt {
	const cached = previewCache.get(path);
	if (cached) return cached;
	let parsed: ParsedPrompt;
	try {
		parsed = parsePromptFile(readFileSync(path, "utf8"));
	} catch {
		parsed = { body: "" };
	}
	previewCache.set(path, parsed);
	return parsed;
}

interface PickerResult {
	entry: PromptEntry;
	mode: SendMode;
}

async function applySelection(pi: ExtensionAPI, ctx: ExtensionContext, entry: PromptEntry, mode: SendMode): Promise<void> {
	const command = `/${entry.name}`;

	if (mode === "immediate") {
		const options: { expandPromptTemplates: boolean; deliverAs?: "steer" | "followUp" } = {
			expandPromptTemplates: true,
		};
		if (!ctx.isIdle()) options.deliverAs = "steer";
		await pi.sendUserMessage(command, options);
		return;
	}

	if (mode === "insertCommand") {
		ctx.ui.pasteToEditor(`${command} `);
		return;
	}

	const expanded = expandTemplate(loadPrompt(entry.path).body);
	if (!ctx.ui.getEditorText()) {
		ctx.ui.setEditorText(expanded);
	} else {
		ctx.ui.pasteToEditor(`\n\n${expanded}`);
	}
}

async function openPicker(pi: ExtensionAPI, ctx: ExtensionContext): Promise<void> {
	if (ctx.mode !== "tui") {
		ctx.ui.notify("prompt picker requires interactive mode", "error");
		return;
	}

	const entries = toPromptEntries(pi.getCommands());
	if (entries.length === 0) {
		ctx.ui.notify("No prompt templates found", "warning");
		return;
	}

	let modeIndex = 0; // default: send now; Tab cycles the three modes

	const result = await ctx.ui.custom<PickerResult | null>((tui, theme, keybindings, done) => {
		const input = new Input({
			prompt: "",
			placeholder: "filter prompts...",
			placeholderStyle: (text) => theme.fg("dim", text),
		});
		let visible = entries;
		let selected = 0;

		const component = {
			capturesViewportInput: true,
			get focused() {
				return input.focused;
			},
			set focused(value: boolean) {
				input.focused = value;
			},
			render(width: number): string[] {
				const panelWidth = Math.min(width, PANEL_MAX_WIDTH);
				const lines: string[] = [];
				const push = (line = "") => {
					lines.push(truncateToWidth(line, panelWidth));
				};

				const accentColor = theme.colors?.accent;
				const darkAccent = accentColor ? mixColors(accentColor, rgbColor(0, 0, 0), 0.25, "srgb") : undefined;
				const modeText = MODES.map((mode, idx) =>
					idx === modeIndex
						? darkAccent
							? theme.style(mode.label, { fg: darkAccent })
							: theme.fg("warning", mode.label)
						: theme.fg("dim", mode.label),
				).join("   ");
				const badgeText = " Prompts: ";
				const badge = theme.colors?.accent
					? theme.style(badgeText, { bg: theme.colors.accent, fg: theme.colors.userMessageText })
					: theme.fg("dim", badgeText);
				push(`${badge}    ${modeText}`);

				for (const inputLine of input.render(panelWidth)) push(inputLine);
				push("");

				const groupScopes = ["project", "user"];
				for (const candidate of entries) {
					if (!groupScopes.includes(candidate.scope)) groupScopes.push(candidate.scope);
				}
				const selectedEntry = visible[selected];
				const start =
					visible.length > MAX_VISIBLE
						? Math.min(Math.max(0, selected - Math.floor(MAX_VISIBLE / 2)), visible.length - MAX_VISIBLE)
						: 0;
				const end = Math.min(visible.length, start + MAX_VISIBLE);
				let flatIndex = 0;
				for (let gi = 0; gi < groupScopes.length; gi++) {
					const scope = groupScopes[gi];
					if (!scope) continue;
					if (gi > 0) push("");
					const groupItems = visible.filter((item) => item.scope === scope);
					const headerPlain = `── ${scopeLabel(scope)} (${groupItems.length}) `;
					const header = headerPlain + "─".repeat(Math.max(0, panelWidth - visibleWidth(headerPlain)));
					push(selectedEntry?.scope === scope ? theme.fg("accent", theme.bold(header)) : theme.fg("dim", header));
					if (groupItems.length === 0) {
						push(theme.fg("dim", "  (none)"));
						continue;
					}
					for (const item of groupItems) {
						const idx = flatIndex++;
						if (idx < start || idx >= end) continue;
						const isSelected = idx === selected;
						const tag = scopeLabel(scope).padEnd(6);
						const namePart = `${isSelected ? ">" : " "} ${tag} ${item.name}`;
						const styledName = isSelected ? theme.fg("warning", namePart) : namePart;
						const desc = item.description ? theme.fg("muted", `  ${item.description}`) : "";
						push(styledName + desc);
					}
				}
				if (visible.length > MAX_VISIBLE) {
					push(theme.fg("dim", `  (${selected + 1}/${visible.length})`));
				}

				push("");
				const previewSuffix = " preview ─";
				const previewLabel = "─".repeat(Math.max(0, panelWidth - visibleWidth(previewSuffix))) + previewSuffix;
				push(theme.fg("mdLink", theme.bold(previewLabel)));
				const entry = visible[selected];
				if (entry) {
					const parsed = loadPrompt(entry.path);
					for (const segment of buildPreviewSegments(entry, parsed, panelWidth)) {
						const styled =
							segment.style === "accent"
								? theme.fg("accent", segment.text)
								: segment.style === "dim"
									? theme.fg("dim", segment.text)
									: segment.style === "strong"
										? theme.fg("text", theme.bold(segment.text))
										: theme.fg("muted", segment.text);
						push(styled);
					}
				} else {
					push(theme.fg("dim", "(no matching prompts)"));
				}

				push("");
				return lines;
			},
			handleInput(data: string): void {
				if (matchesKey(data, "tab")) {
					modeIndex = (modeIndex + 1) % MODES.length;
				} else if (matchesKey(data, "shift+tab")) {
					modeIndex = (modeIndex + MODES.length - 1) % MODES.length;
				} else if (keybindings.matches(data, "tui.select.up")) {
					if (visible.length > 0) selected = (selected + visible.length - 1) % visible.length;
				} else if (keybindings.matches(data, "tui.select.down")) {
					if (visible.length > 0) selected = (selected + 1) % visible.length;
				} else if (matchesKey(data, "pageUp")) {
					selected = Math.max(0, selected - MAX_VISIBLE);
				} else if (matchesKey(data, "pageDown")) {
					selected = Math.min(visible.length - 1, selected + MAX_VISIBLE);
				} else if (keybindings.matches(data, "tui.select.confirm")) {
					const chosen = visible[selected];
					if (chosen) {
						done({ entry: chosen, mode: MODES[modeIndex]?.id ?? "immediate" });
						return;
					}
					return;
				} else if (keybindings.matches(data, "tui.select.cancel")) {
					done(null);
					return;
				} else {
					input.handleInput(data);
					const query = input.getValue();
					visible = filterPrompts(entries, query);
					selected = 0;
				}
				tui.requestRender();
			},
			invalidate() {},
		};
		component.focused = true;
		return component;
	});

	if (!result) return;
	await applySelection(pi, ctx, result.entry, result.mode);
}

export default function (pi: ExtensionAPI) {
	pi.registerShortcut("ctrl+p", {
		description: "Pick a prompt template (project first, then global)",
		handler: async (ctx) => {
			await openPicker(pi, ctx);
		},
	});

	pi.registerCommand("prompts", {
		description: "Pick a prompt template (project first, then global)",
		handler: async (_args, ctx) => {
			await openPicker(pi, ctx);
		},
	});
}
