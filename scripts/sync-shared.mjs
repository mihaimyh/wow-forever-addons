#!/usr/bin/env node
/**
 * Syncs canonical shared libraries from `Shared/` into `<Addon>/Libs/` for any
 * addon whose `.toc` references `Libs\<file>`.
 *
 * Usage:
 *   node scripts/sync-shared.mjs [--check] [--addon <AddonName>]
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const DEFAULT_REPO_ROOT = path.resolve(__dirname, "..");

export function syncSharedLibs({ repoRoot = DEFAULT_REPO_ROOT, addonFilter = null, check = false } = {}) {
	const sharedDir = path.join(repoRoot, "Shared");
	if (!fs.existsSync(sharedDir)) {
		throw new Error(`Missing Shared directory: ${sharedDir}`);
	}

	const entries = fs.readdirSync(repoRoot, { withFileTypes: true });
	const stale = [];
	let syncedCount = 0;
	let checkedCount = 0;

	for (const entry of entries) {
		if (!entry.isDirectory()) continue;
		const addonName = entry.name;
		if (addonName.startsWith(".") || addonName === "Shared" || addonName === "dist" || addonName === "scripts" || addonName === "mcp-server") {
			continue;
		}
		if (addonFilter && addonName !== addonFilter) continue;

		const addonDir = path.join(repoRoot, addonName);
		const tocPath = path.join(addonDir, `${addonName}.toc`);
		if (!fs.existsSync(tocPath)) continue;

		const tocLines = fs.readFileSync(tocPath, "utf8").split(/\r?\n/);
		for (const rawLine of tocLines) {
			const line = rawLine.trim();
			if (!line || line.startsWith("#")) continue;
			const normalized = line.replace(/\\/g, "/");
			const m = normalized.match(/^Libs\/([^/]+)$/);
			if (!m) continue;

			const fileName = m[1];
			const srcPath = path.join(sharedDir, fileName);
			if (!fs.existsSync(srcPath)) continue;

			const dstPath = path.join(addonDir, "Libs", fileName);
			checkedCount++;

			const srcBuf = fs.readFileSync(srcPath);
			const dstExists = fs.existsSync(dstPath);
			const inSync = dstExists && Buffer.compare(srcBuf, fs.readFileSync(dstPath)) === 0;

			if (!inSync) {
				if (check) {
					stale.push(`${addonName}/Libs/${fileName} (${dstExists ? "outdated" : "missing"})`);
				} else {
					fs.mkdirSync(path.dirname(dstPath), { recursive: true });
					fs.writeFileSync(dstPath, srcBuf);
					syncedCount++;
					console.log(`Synced ${addonName}/Libs/${fileName}`);
				}
			}
		}
	}

	if (check && stale.length > 0) {
		throw new Error(
			`Shared libraries out of sync:\n  - ${stale.join("\n  - ")}\nRun: node scripts/sync-shared.mjs`
		);
	}

	return { checkedCount, syncedCount, stale };
}

function parseCliArgs(argv) {
	const opts = { check: false, addonFilter: null };
	for (let i = 0; i < argv.length; i++) {
		const a = argv[i];
		if (a === "--check") opts.check = true;
		else if (a === "--addon" && argv[i + 1]) opts.addonFilter = argv[++i];
	}
	return opts;
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(__filename)) {
	try {
		const opts = parseCliArgs(process.argv.slice(2));
		const res = syncSharedLibs(opts);
		if (opts.check) {
			console.log(`Shared libraries up to date (${res.checkedCount} checked).`);
		} else if (res.syncedCount === 0) {
			console.log(`Shared libraries already in sync (${res.checkedCount} checked).`);
		}
	} catch (err) {
		console.error(`[ERROR] ${err.message}`);
		process.exit(1);
	}
}
