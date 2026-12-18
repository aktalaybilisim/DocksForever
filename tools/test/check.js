// Syntax check of every Lua file the TOC loads (Lua 5.1 grammar, the game's), then unit_test.lua if it exists.
const fs = require("fs");
const path = require("path");
const luaparse = require("luaparse");
const { lua, lauxlib, lualib, to_luastring } = require("fengari");
const luaFiles = require("./toc");

const dir = process.argv[2];
let failed = false;
for (const f of luaFiles(dir)) {
	const src = fs.readFileSync(path.join(dir, f), "latin1"); // raw bytes, as the game's Lua 5.1 reads them
	try {
		luaparse.parse(src, { luaVersion: "5.1", encodingMode: "pseudo-latin1" });
		console.log("OK   " + f);
	} catch (e) {
		failed = true;
		console.log("FAIL " + f + ": " + e.message);
	}
}

// Mistakes that reached players before (pitfalls.md in the wow-addon skill).
const name = path.basename(path.resolve(dir));
const toc = fs.readFileSync(path.join(dir, name + ".toc"), "utf8");
function refuse(bad, what) {
	if (!bad) return;
	failed = true;
	console.log("FAIL " + what);
}
refuse(/^\s*Bindings\.xml\s*$/im.test(toc), name + ".toc lists Bindings.xml: the game loads it by itself");
for (const f of luaFiles(dir)) {
	const src = fs.readFileSync(path.join(dir, f), "utf8").replace(/--.*$/gm, "");
	refuse(/^\s*(ns\.)?lang\s*=\s*"tr"\s*,?\s*$/m.test(src), f + ": Turkish as the default language; it follows GetLocale()");
}

const unit = path.join(__dirname, "unit_test.lua");
if (fs.existsSync(unit)) {
	const L = lauxlib.luaL_newstate();
	lualib.luaL_openlibs(L);
	const src = fs.readFileSync(unit, "utf8").split("%DIR%").join(dir.replace(/\\/g, "/"));
	if (lauxlib.luaL_dostring(L, to_luastring(src)) !== 0) {
		failed = true;
		console.log("LUA ERROR: " + lua.lua_tojsstring(L, -1));
	}
}
process.exit(failed ? 1 : 0);
