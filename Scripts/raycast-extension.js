#!/usr/bin/env node
// Bring a Raycast extension into the repo: its source under RaycastExtensions/<name>/, and the
// build the app ships under Bellpull/Resources/RaycastExtensions/<name>/.
//
// Usage: node Scripts/raycast-extension.js add <GitHub URL> [--replace]
//        node Scripts/raycast-extension.js build <name>
// Needs git, npm and the network. Everything happens in a temporary folder; the repo is written
// last, and a step that fails leaves it as it was. Commit the output.
"use strict";

const { spawnSync } = require("child_process");
const fs = require("fs");
const os = require("os");
const path = require("path");

const ROOT = path.join(__dirname, "..");
const SOURCES = "RaycastExtensions";
const BUILDS = "Bellpull/Resources/RaycastExtensions";

const USAGE = `Usage: node Scripts/raycast-extension.js add <GitHub URL> [--replace]
       node Scripts/raycast-extension.js build <name>`;

/** A reason to stop that the person running this can act on. */
class Stop extends Error {}

function git(cwd, ...args) {
  const run = spawnSync("git", args, {
    cwd,
    encoding: "utf8",
    maxBuffer: 1 << 28,
    env: { ...process.env, GIT_TERMINAL_PROMPT: "0" },
  });
  if (run.error) throw new Stop(`Couldn't run git: ${run.error.message}`);
  if (run.status !== 0) throw new Stop(`git ${args[0]} failed: ${run.stderr.trim()}`);
  return run.stdout;
}

const lines = (text, separator = "\n") => text.split(separator).filter(Boolean);

// MARK: - Names, as RaycastExtensionCatalog spells them

const safeName = (name) => name.replaceAll("/", "-").replaceAll("@", "");
/** The folder an install uses, which keeps an `@`. */
const folderName = (name) => name.replaceAll("/", "-");
const nameKey = (name) => safeName(name).toLowerCase();
const isSafeName = (name) =>
  typeof name === "string" && safeName(name) !== "" && !safeName(name).startsWith(".") && !name.startsWith(".");

// MARK: - GitHub

/** `https://github.com/<owner>/<repo>`, or the `/tree/<ref>/<path>` a browser copies. */
function parseURL(text) {
  const parts = URL.canParse(text) ? lines(new URL(text).pathname, "/").map(decodeURIComponent) : [];
  const [owner, repo, kind, ref, ...folder] = parts;
  const isTree = kind === "tree" && ref;
  if (!text.startsWith("https://github.com/") || !repo || (parts.length > 2 && !isTree)) {
    throw new Stop(`Not a GitHub repository or folder: ${text}`);
  }
  if (ref?.includes("/")) throw new Stop(`Can't tell the ref "${ref}" from the path. Use a commit SHA instead.`);
  return { repository: `https://github.com/${owner}/${repo}`, ref, folder: folder.join("/") };
}

function resolveCommit({ repository, ref }) {
  if (/^[0-9a-f]{40}$/.test(ref ?? "")) return ref;
  const wanted = ref ? [`refs/heads/${ref}`, `refs/tags/${ref}^{}`, `refs/tags/${ref}`] : ["HEAD"];
  const found = new Map(
    lines(git(ROOT, "ls-remote", repository, ...wanted)).map((line) => line.split("\t").reverse()),
  );
  const match = wanted.find((name) => found.has(name));
  if (match) return found.get(match);
  throw new Stop(
    `${repository} has no branch or tag "${ref}". If the ref contains "/", use a full commit SHA instead.`,
  );
}

/** Only this folder's files are fetched: `raycast/extensions` as a whole takes many minutes. */
function download(source, checkout) {
  fs.mkdirSync(checkout);
  git(checkout, "init", "-q");
  git(checkout, "remote", "add", "origin", source.repository);
  git(checkout, "config", "remote.origin.promisor", "true");
  git(checkout, "config", "remote.origin.partialclonefilter", "blob:none");
  git(checkout, "fetch", "-q", "--filter=blob:none", "--depth", "1", "origin", resolveCommit(source));
  const commit = git(checkout, "rev-parse", "FETCH_HEAD^{commit}").trim();
  if (source.folder) {
    const entry = git(checkout, "--literal-pathspecs", "ls-tree", commit, "--", source.folder);
    if (!/^\d+ tree /.test(entry)) throw new Stop(`${source.repository} has no folder "${source.folder}" at ${commit}.`);
    git(checkout, "sparse-checkout", "set", "--no-cone", `/${source.folder.replace(/[\\*?[\]!# ]/g, "\\$&")}/`);
  }
  git(checkout, "checkout", "-q", commit);
  return commit;
}

/** `LICENSE`, `LICENSE.md`, `LICENSE-MIT`, `UNLICENSE`, `COPYING.LESSER`; not a `license-check.ts`. */
const isLicense = (name) => /^((un)?licen[cs]e|copying)([.-].*)?$/i.test(name) && !/\.([cm]?[jt]sx?|json)$/i.test(name);

/** The repository's own license. The extension's folder may hold one for an icon only, so it comes second. */
function readLicense(checkout, commit, folder) {
  for (const at of new Set(["", folder])) {
    const files = lines(git(checkout, "ls-tree", "-z", at ? `${commit}:${at}` : commit), "\0")
      .map((entry) => entry.match(/^100\d+ blob (\S+)\t(.*)$/))
      .filter((entry) => entry && isLicense(entry[2]));
    if (files.length) return files.map(([, blob]) => git(checkout, "cat-file", "blob", blob)).join("\n");
  }
  throw new Stop("The repository has no license file.");
}

// MARK: - What goes into the repo

function copy(from, to) {
  fs.mkdirSync(path.dirname(to), { recursive: true });
  fs.cpSync(from, to, { recursive: true, verbatimSymlinks: true });
}

/** Without the store's artwork, and without what the extension itself keeps out of git. */
function copySource(from, to, scratch) {
  // A repository of its own, so only the extension's .gitignore files decide.
  const own = path.join(scratch, "own");
  copy(from, own);
  for (const name of [".git", "metadata", "media", "node_modules"]) {
    fs.rmSync(path.join(own, name), { recursive: true, force: true });
  }
  git(own, "init", "-q");
  const kept = git(own, "-c", "core.excludesFile=/dev/null", "ls-files", "-z", "--others", "--exclude-standard");
  fs.mkdirSync(to, { recursive: true });
  for (const file of lines(kept, "\0")) copy(path.join(own, file), path.join(to, file));
}

function readManifest(folder) {
  let manifest;
  try {
    manifest = JSON.parse(fs.readFileSync(path.join(folder, "package.json"), "utf8"));
  } catch {
    throw new Stop("Not a Raycast extension: it has no readable package.json.");
  }
  const commands = Array.isArray(manifest?.commands) ? manifest.commands : [];
  const usable = (command) => isSafeName(command?.name) && !command.name.includes("/") && command.title;
  if (!isSafeName(manifest?.name) || !commands.length || !commands.every(usable)) {
    throw new Stop("Not a Raycast extension: package.json has no usable name and commands.");
  }
  return manifest;
}

function check(source) {
  const manifest = readManifest(source);
  if (manifest.platforms && !manifest.platforms.some((name) => name.toLowerCase() === "macos")) {
    throw new Stop(`${manifest.name} doesn't support macOS.`);
  }
  if (!manifest.license) throw new Stop(`${manifest.name} declares no license in package.json.`);
  if (!fs.existsSync(path.join(source, "package-lock.json"))) {
    throw new Stop(`${manifest.name} has no package-lock.json, so its build can't be repeated.`);
  }
  if (fs.readdirSync(source, { recursive: true }).some((file) => path.basename(file) === "Cargo.toml")) {
    throw new Stop(`${manifest.name} contains Rust, which this script doesn't build.`);
  }
  return manifest;
}

/** Built from a copy, because `ray` writes into the source it builds. */
function build(source, manifest, output, scratch) {
  if (nameKey(manifest.name) === "sips") throw new Stop("Image Modification is built with BellpullKit.");
  if (nameKey(manifest.name) === "safari") throw new Stop("Safari is built with BellpullKit.");
  if (nameKey(manifest.name) === "speedtest") throw new Stop("Speedtest is built with BellpullKit.");
  if (nameKey(manifest.name) === "uuid-generator") throw new Stop("UUID Generator is built with BellpullKit.");
  const work = path.join(scratch, "work");
  const built = path.join(scratch, "built");
  copy(source, work);
  const run = (command, args) => {
    console.log(`$ ${path.basename(command)} ${args.join(" ")}`);
    const { status, error } = spawnSync(command, args, { cwd: work, stdio: ["ignore", "inherit", "inherit"] });
    if (status !== 0) throw new Stop(`${path.basename(command)} failed${error ? `: ${error.message}` : "."}`);
  };
  run("npm", ["ci", "--ignore-scripts", "--include=dev", "--no-audit", "--no-fund"]);
  const ray = path.join(work, "node_modules/.bin/ray");
  if (!fs.existsSync(ray)) throw new Stop(`${manifest.name} isn't built with ray.`);
  dropMisleadingMaps(path.join(work, "node_modules"));
  run(ray, ["build", "-e", "dist", "-o", built, "--non-interactive"]);

  const files = manifest.commands.map((command) => `${command.name}.js`);
  const missing = files.filter((file) => !fs.existsSync(path.join(built, file)));
  if (missing.length) throw new Stop(`The build of ${manifest.name} lacks ${missing.join(", ")}.`);
  // What an install copies. The rest of the build is for Raycast.
  for (const file of ["package.json", ...files]) copy(path.join(built, file), path.join(output, file));
  for (const folder of ["assets", "node_modules"]) {
    if (fs.existsSync(path.join(built, folder))) copy(path.join(built, folder), path.join(output, folder));
  }
  const dependencies = path.join(output, "node_modules");
  const bundled = fs.existsSync(dependencies)
    ? fs.readdirSync(dependencies, { recursive: true }).filter((file) => file.endsWith(".js.map"))
    : [];
  const maps = [...files.map((file) => `${file}.map`), ...bundled.map((file) => path.join("node_modules", file))];
  const licenses = packageLicenses(built, maps, work);
  if (licenses) fs.writeFileSync(path.join(output, "THIRD-PARTY-LICENSES.txt"), licenses);
  // Source maps name this build's temporary folder, so they would change on every run.
  for (const file of bundled) fs.rmSync(path.join(dependencies, file));
}

/** Keeps a package's own map only if it leads to that package: ray's maps repeat whatever it says. */
function dropMisleadingMaps(folder) {
  for (const name of fs.readdirSync(folder, { recursive: true })) {
    const file = path.join(folder, name);
    const owner = file.match(/^.*\/node_modules\/(?:@[^/]+\/)?[^/]+\//)?.[0];
    if (!owner || !/\.[cm]?js\.map$/.test(name) || !fs.statSync(file).isFile()) continue;
    let map;
    try {
      map = JSON.parse(fs.readFileSync(file, "utf8"));
    } catch {
      // Not a map: removed below.
    }
    const root = map?.sourceRoot ?? "";
    const isOwn = (source) =>
      typeof source === "string" && ![root, source].some((part) => /^([a-z][\w+.-]*:|\/\/)/i.test(part))
      && path.resolve(path.dirname(file), root, source).startsWith(owner);
    if (!Array.isArray(map?.sources) || typeof root !== "string" || !map.sources.every(isOwn)) fs.rmSync(file);
  }
}

/** The licenses of the npm packages compiled into the shipped files, which only the source maps name. */
function packageLicenses(built, maps, work) {
  // A map leads from the folder ray was given to the resolved path of the package.
  const root = fs.realpathSync(work);
  const packages = new Map();
  for (const map of maps) {
    if (!fs.existsSync(path.join(built, map))) throw new Stop(`The build has no ${map} to tell its packages from.`);
    const { sources, sourceRoot } = JSON.parse(fs.readFileSync(path.join(built, map), "utf8"));
    for (const source of sources) {
      // ray's names for its own runtime and for the extension's compiled Swift.
      if (/^(raycast-shared|swift):/.test(source)) continue;
      const file = path.resolve(path.dirname(path.join(built, map)), sourceRoot ?? "", source);
      const match = file.match(/^(.*)\/node_modules\/((?:@[^/]+\/)?[^/]+)\//);
      // ray's own wrappers sit in the build, not in a package.
      if (match && file.startsWith(`${built}/node_modules/`)) continue;
      if (!match && file.startsWith(`${root}/`)) continue;
      if (!match) throw new Stop(`Can't tell which package ${source} in ${map} belongs to.`);
      // npm may have put a nested package further up.
      let parent = match[1];
      while (parent.startsWith(root) && !fs.existsSync(path.join(parent, "node_modules", match[2], "package.json"))) {
        parent = path.dirname(parent);
      }
      if (!parent.startsWith(root)) throw new Stop(`Can't find ${match[2]}, which ${map} was built from.`);
      const folder = path.join(parent, "node_modules", match[2]);
      const { name, version, license } = JSON.parse(fs.readFileSync(path.join(folder, "package.json"), "utf8"));
      packages.set(`${name} ${version}`, { folder, license });
    }
  }
  return [...packages].sort(([a], [b]) => (a < b ? -1 : 1)).map(([title, { folder, license }]) => {
    const texts = fs.readdirSync(folder).filter((file) => isLicense(file) || /^notice([.-].*)?$/i.test(file)).sort()
      .map((file) => fs.readFileSync(path.join(folder, file), "utf8").replaceAll("\r\n", "\n").trim());
    const declared = typeof license === "string" ? license : "no license";
    const body = texts.length ? texts.join("\n\n") : `No license file in the package; its package.json declares ${declared}.`;
    return `${"=".repeat(80)}\n${title}\n${"=".repeat(80)}\n\n${body}\n`;
  }).join("\n");
}

/** At the final paths, since a nested .gitignore only applies where it sits. */
function refuseIgnored(staged) {
  copy(path.join(ROOT, ".gitignore"), path.join(staged, ".gitignore"));
  git(staged, "init", "-q");
  const ignored = lines(
    git(staged, "ls-files", "-z", "--others", "--ignored", "--exclude-standard"), "\0");
  if (ignored.length) {
    throw new Stop(`Git would ignore these files, so they would never be committed:\n  ${ignored.join("\n  ")}`);
  }
}

// MARK: - Writing the repo

/** Moves whole folders into place, and puts every one back if any of them fails. */
function replaceFolders(staged, folders) {
  // Beside the targets, because a rename can't cross volumes. `build/` is ignored.
  fs.mkdirSync(path.join(ROOT, "build"), { recursive: true });
  const holding = fs.mkdtempSync(path.join(ROOT, "build/raycast-extension-"));
  const undo = [];
  try {
    folders.forEach((folder, index) => copy(path.join(staged, folder), path.join(holding, `new-${index}`)));
    folders.forEach((folder, index) => {
      const target = path.join(ROOT, folder);
      const old = path.join(holding, `old-${index}`);
      if (fs.existsSync(target)) {
        fs.renameSync(target, old);
        undo.unshift(() => fs.renameSync(old, target));
      }
      fs.renameSync(path.join(holding, `new-${index}`), target);
      undo.unshift(() => fs.renameSync(target, path.join(holding, `new-${index}`)));
    });
  } catch (error) {
    for (const step of undo) step();
    throw new Stop(`Couldn't write the repo, which is unchanged: ${error.message}`);
  } finally {
    fs.rmSync(holding, { recursive: true, force: true });
  }
}

function refuseTaken(manifest, replace) {
  const folder = folderName(manifest.name);
  const targets = [`${SOURCES}/${folder}`, `${BUILDS}/${folder}`];
  for (const parent of [SOURCES, BUILDS]) {
    for (const entry of fs.readdirSync(path.join(ROOT, parent), { withFileTypes: true })) {
      if (!entry.isDirectory() || nameKey(entry.name) !== nameKey(manifest.name)) continue;
      const shipped = path.join(ROOT, BUILDS, entry.name, "package.json");
      const name = fs.existsSync(shipped) ? JSON.parse(fs.readFileSync(shipped, "utf8")).name : entry.name;
      if (entry.name !== folder || (fs.existsSync(shipped) && name !== manifest.name)) {
        throw new Stop(`${manifest.name} would share its data with the built-in ${name}.`);
      }
      if (!replace) throw new Stop(`${name} is already built in. Pass --replace to replace it.`);
    }
  }
  if (git(ROOT, "--literal-pathspecs", "status", "--porcelain", "--untracked-files=all", "--", ...targets)) {
    throw new Stop(`${manifest.name} has uncommitted changes. Commit or discard them first.`);
  }
}

// MARK: - Commands

function add(url, replace, scratch) {
  const source = parseURL(url);
  const checkout = path.join(scratch, "checkout");
  const commit = download(source, checkout);
  const staged = path.join(scratch, "staged");
  const kept = path.join(scratch, "source");
  copySource(path.join(checkout, source.folder), kept, scratch);
  const manifest = check(kept);
  const license = readLicense(checkout, commit, source.folder);
  refuseTaken(manifest, replace);

  const folder = folderName(manifest.name);
  const own = path.join(staged, SOURCES, folder);
  build(kept, manifest, path.join(staged, BUILDS, folder), scratch);
  copy(kept, path.join(own, "source"));
  fs.writeFileSync(path.join(own, "LICENSE"), license);
  const origin = { repository: source.repository, path: source.folder, commit };
  fs.writeFileSync(path.join(own, "source.json"), `${JSON.stringify(origin, null, 2)}\n`);
  // Added by hand for the binaries an extension carries, so a new version keeps it.
  const thirdParty = path.join(ROOT, SOURCES, folder, "third-party");
  if (fs.existsSync(thirdParty)) copy(thirdParty, path.join(own, "third-party"));
  refuseIgnored(staged);
  // Again: a build can take minutes, and the repo may have changed meanwhile.
  refuseTaken(manifest, replace);
  replaceFolders(staged, [`${SOURCES}/${folder}`, `${BUILDS}/${folder}`]);
  console.log(`Added ${manifest.name} from ${commit}.`);
}

function rebuild(name, scratch) {
  const source = path.join(ROOT, SOURCES, name, "source");
  if (!isSafeName(name) || name !== folderName(name) || !fs.existsSync(source)) {
    throw new Stop(`There is no ${SOURCES}/${name}/source.`);
  }
  const kept = path.join(scratch, "source");
  copySource(source, kept, scratch);
  const manifest = check(kept);
  if (folderName(manifest.name) !== name) throw new Stop(`package.json now names it ${manifest.name}, not ${name}.`);
  const staged = path.join(scratch, "staged");
  build(kept, manifest, path.join(staged, BUILDS, name), scratch);
  refuseIgnored(staged);
  replaceFolders(staged, [`${BUILDS}/${name}`]);
  console.log(`Built ${name}.`);
}

function main(args) {
  const [command, target] = args.filter((arg) => arg !== "--replace");
  const replace = args.includes("--replace");
  const isAdd = command === "add";
  if (!target || args.length !== (replace ? 3 : 2) || (!isAdd && (command !== "build" || replace))) {
    throw new Stop(USAGE);
  }
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "raycast-extension-"));
  try {
    if (isAdd) add(target, replace, scratch);
    else rebuild(target, scratch);
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
}

try {
  main(process.argv.slice(2));
} catch (error) {
  if (!(error instanceof Stop)) throw error;
  console.error(error.message);
  process.exitCode = 1;
}
