/* BEGIN drive-dials */
/*
 * A gear beside "System Information" on the Dashboard opens an editor for the
 * dials: add, change, rename, move and remove them, and set how many go in a
 * row. A dial shows the CPU, memory, a disk, all disks together or one
 * filesystem. A click on a disk dial opens the page of that disk. The module
 * puts this in Authentic Theme's add-on file, scripts.js, and takes it out when
 * it is uninstalled; no Webmin or theme file is changed. The figures and the choice come from the Drive Dials module
 * (drive-dials/dials.cgi). If anything needed is missing, nothing is touched
 * and the Dashboard is the stock one.
 */
(function () {
	"use strict";
	var data = null, draft = null, open = -1, note = "", saving = false;
	var asked = 0, turn = 0, timer = null, seen = null, watched = null, place = "";
	var SIZES = [11, 14, 17, 20]; // text on the dials, in pixels
	var STOCK = { cpu: true, mem: true, virt: true }; // drawn by the theme itself
	// a text of the module, in the language of the user
	var T = function (key) {
		var args = arguments;
		return String((data && data.text && data.text[key]) || key).replace(/\$(\d)/g, function (m, n) { return args[n]; });
	};
	/* global plugins, v___location_prefix */ // the theme's own globals, not on window
	var url = function (p) { return (typeof v___location_prefix === "string" ? v___location_prefix : "") + "/drive-dials/" + p; };
	var copy = function (x) { return JSON.parse(JSON.stringify(x)); };
	var tidy = function (l) {
		return { per_row: l.per_row, font: l.font, dials: l.dials.map(function (d) { return { id: d.id, name: Array.from(d.name.trim()).slice(0, 40).join("").trim() }; }) };
	};

	// ------------------------------------------------------------------ server
	function load(layout) {
		if (saving) return;
		var me = ++turn, o = { credentials: "same-origin", headers: { "X-Requested-With": "XMLHttpRequest" } };
		asked = Date.now();
		if (layout) {
			saving = true;
			o.method = "POST";
			o.headers["Content-Type"] = "application/x-www-form-urlencoded";
			o.body = "layout=" + encodeURIComponent(JSON.stringify(layout));
		}
		fetch(url("dials.cgi"), o).then(function (r) {
			if (!r.ok) throw new Error(r.status);
			return r.json();
		}).then(function (d) {
			if (!Array.isArray(d.disks) || !Array.isArray(d.fs) || !d.layout || !Array.isArray(d.layout.dials)) throw new Error("answer");
			if (layout && JSON.stringify(tidy(d.layout)) !== JSON.stringify(layout)) throw new Error("not saved");
			if (me !== turn) return;
			data = d;
			if (layout) shut(true);
		}).catch(function () {
			if (layout) note = T("notsaved");
		}).then(function () {
			if (layout) { saving = false; if (draft) editor(find()); }
			draw();
		});
	}

	// --------------------------------------------------------------- dashboard
	function find() {
		var $ = window.jQuery, box = document.getElementById("system-status");
		if (!$ || !$.fn.easyPieChart || !box) return null;
		var stock = {}, any = null, row = null;
		["cpu", "mem", "virt", "disk"].forEach(function (k) {
			var p = box.querySelector('.piechart[data-charts="sysinfo_' + k + '_percent"]');
			if (!p) return;
			stock[k] = p; any = any || p;
		});
		var model = any && $(any).data("easyPieChart"), cell = any && any.closest(".text-center");
		row = cell && cell.parentElement;
		if (!model || !row || !row.classList.contains("row")) return null;
		return { $: $, box: box, stock: stock, any: any, model: model, cell: cell, row: row };
	}

	// What a dial can show. Without t only the figures of disks are known.
	function sources(t) {
		var a = [];
		Object.keys(STOCK).forEach(function (k) {
			if (t.stock[k]) a.push({ id: k, stock: true, name: usual(t.stock[k]) || T(k), info: "" });
		});
		data.disks.forEach(function (d) {
			a.push({ id: "disk" + d.num, name: T("disk", d.num), info: d.size + ": " + d.dirs.join(", "), percent: d.percent, tip: d.dirs.join(", ") + ": " + d.text, num: d.num });
		});
		if (data.all) a.push({ id: "all", name: T("all"), info: T("together"), percent: data.all.percent, tip: data.all.text, num: data.disks[0].num });
		data.fs.forEach(function (f) {
			a.push({ id: "fs:" + f.dir, name: f.dir, info: T("part", f.num), percent: f.percent, tip: f.dir + ": " + f.text, num: f.num });
		});
		return a;
	}

	function source(t, id) {
		var s = sources(t).filter(function (x) { return x.id === id; })[0];
		if (s) return s;
		var n = /^disk(\d+)$/.exec(id);
		return { id: id, gone: true, stock: !!STOCK[id], name: n ? T("disk", n[1]) : STOCK[id] || id === "all" ? T(id) : id.slice(3), info: T("gone"), tip: T("gonetip") };
	}

	// The theme's own label, remembered before we rename it
	function usual(p) {
		var l = p.querySelector(".label");
		if (!l) return "";
		if (!l.hasAttribute("data-dd-name")) l.setAttribute("data-dd-name", l.textContent.trim());
		return l.getAttribute("data-dd-name");
	}

	function fit(l, size) { l.style.maxWidth = Math.round(size * 0.72) + "px"; }

	function dial(t, s, name) {
		var c = document.createElement("div");
		c.className = t.cell.className.replace(/\bdd-off\b/g, "") + " dd-disk";
		c.innerHTML = '<span class="piechart"><div class="data-cnt"><span class="percent"></span><span class="label"></span></div></span>';
		var p = c.firstChild, n = p.querySelector(".percent"), l = p.querySelector(".label");
		var n0 = t.any.querySelector(".percent"), l0 = t.any.querySelector(".label"), o = {};
		p.setAttribute("data-charts", "storage_" + (s.num || 0));
		p.setAttribute("data-percent", s.gone ? 0 : s.percent);
		p.style.cssText = t.any.style.cssText + (s.gone ? "" : ";cursor:pointer");
		n.style.cssText = n0 ? n0.style.cssText : "";
		l.style.cssText = l0 ? l0.style.cssText : "";
		l.textContent = name;
		fit(l, t.model.options.size);
		p.title = (name === s.name ? "" : name + " = " + s.name + ". ") + s.tip;
		t.row.appendChild(c);
		["barColor", "trackColor", "scaleColor", "scaleLength", "lineCap", "lineWidth", "trackWidth", "size", "rotate"].forEach(function (k) { o[k] = t.model.options[k]; });
		o.animate = { enabled: false, duration: 0 };
		t.$(p).easyPieChart(o);
		if (s.gone) { n.textContent = "?"; c.classList.add("dd-gone"); return; }
		n.textContent = s.percent;
		p.setAttribute("role", "link"); p.tabIndex = 0;
		p.setAttribute("aria-label", T("full", name, s.percent));
		var go = function (e) {
			e.preventDefault(); e.stopPropagation();
			if (draft && JSON.stringify(tidy(draft)) !== JSON.stringify(tidy(data.layout))) {
				note = T("unsaved"); editor(find()); return;
			}
			if (draft) shut();
			var u = url("index.cgi?disk=" + s.num);
			try { plugins.pjax.page.link.get(u); } catch (x) { window.location.href = u + "&xnavigation=1"; }
		};
		p.addEventListener("click", go);
		p.addEventListener("keydown", function (e) { if (e.key === "Enter") go(e); });
	}

	function draw() {
		var t = find();
		// gone for a moment while the theme refreshes it: keep the unsaved changes; another page: drop them
		if (!t) { if (draft && location.href !== place) { draft = null; open = -1; note = ""; } return; }
		if (seen !== t.row) { seen = t.row; load(); } // meanwhile the last figures
		if (!data || !data.disks.length) return;
		gear(t);
		if (!document.getElementById("dd-gear")) return;
		if (watched !== t.row && window.ResizeObserver) { // the left menu opening or closing
			watched = t.row; new ResizeObserver(soon).observe(t.row);
		}
		var size = t.model.options.size, want = (draft || data.layout).dials, per = (draft || data.layout).per_row, font = (draft || data.layout).font;
		// a dial that is not in the row at all (memory on a server without swap) takes no room
		want = want.filter(function (d) { return !STOCK[d.id] || t.stock[d.id]; });
		var room = Math.max(1, Math.floor(t.row.clientWidth / (size + 24)));
		var cols = Math.max(1, Math.min(per, room, want.length));
		var state = JSON.stringify([data.disks, data.fs, data.all, want, cols, size, font]);
		var ours = want.filter(function (d) { return !STOCK[d.id]; }).length;
		if (t.row.getAttribute("data-dd") !== state || t.row.querySelectorAll(".dd-disk").length !== ours) {
			Array.prototype.forEach.call(t.row.querySelectorAll(".dd-disk"), function (e) { e.remove(); });
			Object.keys(t.stock).forEach(function (k) { usual(t.stock[k]); t.stock[k].closest(".text-center").classList.add("dd-off"); });
			want.forEach(function (d) {
				var s = source(t, d.id), name = d.name.trim() || s.name, p = t.stock[d.id];
				if (!s.stock) { dial(t, s, name); return; }
				var c = p.closest(".text-center"), l = p.querySelector(".label");
				c.classList.remove("dd-off");
				if (l) { if (l.textContent !== name) l.textContent = name; fit(l, size); }
				t.row.appendChild(c);
			});
			t.row.style.setProperty("--dd-width", (Math.floor(10000 / cols) / 100) + "%");
			t.row.style.setProperty("--dd-font", font + "px");
			t.row.setAttribute("data-dd", state);
		}
		if (draft && !document.getElementById("dd-edit")) editor(t); // the theme rebuilt the Dashboard meanwhile
	}

	// ------------------------------------------------------------------ editor
	function el(tag, attrs, kids) {
		var e = document.createElement(tag);
		Object.keys(attrs || {}).forEach(function (k) {
			if (k === "text") e.textContent = attrs[k];
			else if (k === "click") e.addEventListener("click", function (ev) { ev.preventDefault(); ev.stopPropagation(); attrs.click(); });
			else if (attrs[k] !== false && attrs[k] != null) e.setAttribute(k, attrs[k] === true ? "" : attrs[k]);
		});
		(kids || []).forEach(function (k) { if (k) e.appendChild(k); });
		return e;
	}
	function icon(i) { return el("i", { "class": "fa fa-fw " + i, "aria-hidden": "true" }); }

	function shut(focus) {
		var m = document.getElementById("dd-edit"), g = document.getElementById("dd-gear");
		draft = null; open = -1; note = "";
		if (m) m.remove();
		if (g) { g.setAttribute("aria-expanded", "false"); if (focus) g.focus(); }
	}

	function move(from, to) {
		var d = draft.dials.splice(from, 1)[0];
		draft.dials.splice(to, 0, d);
		open = -1;
	}

	// Drag by the handle, with a mouse or a finger. The lines around the dragged
	// one are moved, never the line itself, or a finger would lose its hold.
	function grab(e, line, list) {
		if (e.button) return;
		e.preventDefault();
		var from = Array.prototype.indexOf.call(list.children, line);
		line.classList.add("dd-held");
		function on(ev) {
			var up = line.previousElementSibling, down = line.nextElementSibling, r;
			if (up && (r = up.getBoundingClientRect(), ev.clientY < r.top + r.height / 2)) list.insertBefore(up, line.nextElementSibling);
			else if (down && (r = down.getBoundingClientRect(), ev.clientY > r.top + r.height / 2)) list.insertBefore(down, line);
		}
		function off(ev) {
			["pointermove", "pointerup", "pointercancel"].forEach(function (n) { document.removeEventListener(n, n === "pointermove" ? on : off, true); });
			line.classList.remove("dd-held");
			if (!draft) return;
			var to = Array.prototype.indexOf.call(list.children, line);
			if (ev.type === "pointerup" && to >= 0 && to !== from) move(from, to);
			editor(find()); draw();
		}
		document.addEventListener("pointermove", on, true);
		document.addEventListener("pointerup", off, true);
		document.addEventListener("pointercancel", off, true);
	}

	function editor(t, focus) {
		if (!t || !draft) return;
		var before = document.getElementById("dd-edit"), all = sources(t);
		var again = function (f) { editor(find(), f); draw(); };
		var used = function (id, but) { return draft.dials.some(function (d, i) { return i !== but && d.id === id; }); };
		var spare = all.filter(function (s) { return !used(s.id, -1); })[0] || all.filter(function (s) { return !s.stock; })[0];

		var list = el("div", { "class": "dd-list" });
		draft.dials.forEach(function (d, i) {
			var s = source(t, d.id), name = d.name.trim() || s.name, last = draft.dials.length - 1;
			var info = (d.name.trim() && d.name.trim() !== s.name ? s.name + ", " : "") + s.info;
			var handle = el("span", { "class": "dd-grip", title: T("drag") }, [icon("fa-bars")]);
			var line = el("div", { "class": "dd-line" }, [
				handle,
				el("span", { "class": "dd-name", text: name }),
				el("span", { "class": "dd-info", text: info.replace(/, $/, "") }),
				el("span", { "class": "dd-acts" }, [
					el("button", { type: "button", id: "dd-up-" + i, text: T("up"), "aria-label": T("moveup", name), disabled: i === 0, click: function () { move(i, i - 1); again(i - 1 ? "dd-up-" + (i - 1) : "dd-down-0"); } }),
					el("button", { type: "button", id: "dd-down-" + i, text: T("down"), "aria-label": T("movedown", name), disabled: i === last, click: function () { move(i, i + 1); again(i + 1 < last ? "dd-down-" + (i + 1) : "dd-up-" + last); } }),
					el("button", { type: "button", id: "dd-open-" + i, "aria-label": T(open === i ? "closeof" : "editof", name), "aria-expanded": open === i ? "true" : "false", text: T(open === i ? "close" : "edit"), click: function () { open = open === i ? -1 : i; again(open === i ? "dd-what" : "dd-open-" + i); } }),
					el("button", { type: "button", id: "dd-remove-" + i, "aria-label": T("removeof", name), text: T("remove"), click: function () { draft.dials.splice(i, 1); open = -1; again(draft.dials.length ? "dd-remove-" + Math.min(i, last - 1) : "dd-add"); } })
				])
			]);
			handle.addEventListener("pointerdown", function (e) { grab(e, line, list); });
			if (open === i) {
				var what = el("select", { id: "dd-what" }, all.map(function (x) {
					return el("option", { value: x.id, selected: x.id === d.id, disabled: x.stock && used(x.id, i), text: x.name + (x.info ? " (" + x.info + ")" : "") });
				}));
				if (s.gone) what.insertBefore(el("option", { value: d.id, selected: true, text: s.name + " (" + s.info + ")" }), what.firstChild);
				what.addEventListener("change", function () { d.id = what.value; again("dd-what"); });
				var nm = el("input", { type: "text", id: "dd-called", maxlength: 40, placeholder: s.name, value: d.name, autocomplete: "off" });
				nm.addEventListener("input", function () { d.name = nm.value; line.querySelector(".dd-name").textContent = d.name.trim() || s.name; soon(); });
				nm.addEventListener("keydown", function (e) { if (e.key === "Enter") { e.preventDefault(); open = -1; again("dd-open-" + i); } });
				line.appendChild(el("div", { "class": "dd-form" }, [
					el("label", { "for": "dd-what", text: T("shows") }), what,
					el("label", { "for": "dd-called", text: T("name") }), nm
				]));
			}
			list.appendChild(line);
		});

		var per = el("input", { type: "number", id: "dd-per", min: 1, max: 20, step: 1, value: draft.per_row });
		per.addEventListener("input", function () { var n = parseInt(per.value, 10); if (n >= 1 && n <= 20) { draft.per_row = n; soon(); } });
		per.addEventListener("change", function () { per.value = draft.per_row; });

		var text = el("select", { id: "dd-text" }, SIZES.map(function (z, i) {
			return el("option", { value: z, selected: z === draft.font, text: T("size" + (i + 1)) });
		}));
		text.addEventListener("change", function () { draft.font = parseInt(text.value, 10); soon(); });

		var box = el("div", { id: "dd-edit", role: "group", "aria-label": T("title") }, [
			el("div", { "class": "dd-head", text: T("title") }),
			el("div", { "class": "dd-per dd-text" }, [el("label", { "for": "dd-text", text: T("textsize") }), text]),
			draft.dials.length ? list : el("div", { "class": "dd-none", text: T("none") }),
			el("button", { type: "button", id: "dd-add", "class": "dd-add", disabled: !spare, click: function () {
				draft.dials.push({ id: spare.id, name: "" }); open = draft.dials.length - 1; again("dd-what");
			} }, [icon("fa-plus"), document.createTextNode(" " + T("add"))]),
			el("div", { "class": "dd-per" }, [el("label", { "for": "dd-per", text: T("perrow") }), per,
				el("span", { "class": "dd-hint", text: T("hint") })]),
			note ? el("div", { "class": "dd-note", role: "alert", text: note }) : null,
			el("div", { "class": "dd-foot" }, [
				el("button", { type: "button", id: "dd-save", "class": "btn btn-success", disabled: saving, text: T(saving ? "saving" : "save"), click: function () { note = ""; load(tidy(draft)); again(); } }),
				el("button", { type: "button", id: "dd-cancel", "class": "btn btn-default", text: T("cancel"), click: function () { shut(true); draw(); } }),
				el("button", { type: "button", id: "dd-standard", "class": "btn btn-default", title: T("standardtip"), text: T("standard"), click: function () { draft = copy(data.standard); open = -1; again("dd-save"); } })
			])
		]);
		// the theme has shortcuts on single keys
		["keydown", "keyup", "keypress"].forEach(function (n) {
			box.addEventListener(n, function (e) {
				e.stopPropagation();
				if (n === "keydown" && e.key === "Escape") { shut(true); draw(); }
			});
		});
		if (before) before.replaceWith(box); else t.row.insertAdjacentElement("afterend", box);
		var g = document.getElementById("dd-gear"), f = focus && document.getElementById(focus);
		if (g) g.setAttribute("aria-expanded", "true");
		if (f) f.focus({ preventScroll: true });
	}

	function gear(t) {
		if (document.getElementById("dd-gear")) return;
		var h = t.box.querySelector(".panel-title"), after = null;
		if (!h) return;
		Array.prototype.forEach.call(h.childNodes, function (n) { if (!after && n.nodeType === 3 && n.nodeValue.trim()) after = n; });
		var g = el("button", { type: "button", id: "dd-gear", title: T("gear"), "aria-label": T("gear"), "aria-expanded": "false", click: function () {
			if (draft) { shut(true); draw(); return; }
			var now = find();
			if (!now || !data) return;
			draft = copy(data.layout); place = location.href; editor(now, "dd-add"); draw();
			document.getElementById("dd-edit").scrollIntoView({ block: "nearest" }); // many rows push it off the screen
		} }, [icon("fa-cog")]);
		h.insertBefore(g, after ? after.nextSibling : null);
	}

	var css = document.createElement("style");
	css.textContent =
		"#system-status .dd-off{display:none!important}" +
		"#system-status .row[data-dd]{display:flex;flex-wrap:wrap;justify-content:center;row-gap:16px}" +
		"#system-status .row[data-dd]::before,#system-status .row[data-dd]::after{display:none}" +
		"#system-status .row[data-dd]>.text-center{flex:0 0 var(--dd-width);width:var(--dd-width);max-width:none;float:none}" +
		"#system-status .row[data-dd] .piechart .label{text-transform:none!important;font-size:var(--dd-font,14px)!important;line-height:1.2;text-align:right;white-space:normal;overflow-wrap:anywhere;display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:2;overflow:hidden}" + // as typed
		"#system-status .dd-gone{opacity:.5}#system-status .dd-gone .percent:after{content:''}" +
		"#dd-gear{background:none;border:0;padding:0 4px;margin-left:4px;color:inherit;opacity:.65;cursor:pointer;line-height:1}" +
		"#dd-gear:hover,#dd-gear:focus,#dd-gear[aria-expanded=true]{opacity:1}" +
		"#dd-edit{max-width:680px;margin:18px auto 8px;padding:12px 14px;border:4px solid rgba(128,128,128,.6);border-radius:6px;font-size:13px;text-align:left}" +
		"#dd-edit .dd-head{padding-bottom:10px;font-size:20px;line-height:1.3;font-weight:600}" +
		"#dd-edit .dd-line{display:flex;flex-wrap:wrap;align-items:center;gap:4px 10px;padding:5px 0;border-top:1px solid rgba(128,128,128,.25)}" +
		"#dd-edit .dd-held{background:rgba(128,128,128,.25)}" +
		"#dd-edit .dd-grip{padding:4px;cursor:grab;opacity:.6;touch-action:none;user-select:none}" +
		"#dd-edit .dd-name{font-weight:600;overflow-wrap:anywhere}#dd-edit .dd-info{flex:1 1 90px;opacity:.7;font-size:12px;overflow-wrap:anywhere}" +
		"#dd-edit .dd-acts{display:flex;gap:4px;margin-left:auto}" +
		"#dd-edit .dd-acts button,#dd-edit .dd-add{min-height:28px;padding:3px 8px;border:1px solid rgba(128,128,128,.45);border-radius:3px;background:none;color:inherit;cursor:pointer}" +
		"#dd-edit .dd-acts button:hover,#dd-edit .dd-add:hover{background:rgba(128,128,128,.18)}" +
		"#dd-edit button:focus-visible{outline:2px solid currentColor;outline-offset:1px}" +
		"#dd-edit button:disabled{opacity:.35;cursor:default}" +
		"#dd-edit .dd-form{display:grid;grid-template-columns:auto minmax(0,1fr);align-items:center;gap:6px 10px;flex:1 0 100%;padding:4px 0 8px 34px}" +
		"#dd-edit label{margin:0;font-weight:400}" +
		"#dd-edit select,#dd-edit input{height:30px;margin:0!important;padding:3px 6px;border:1px solid rgba(128,128,128,.6);border-radius:3px;background:transparent;color:inherit;font-size:13px}" +
		"#dd-edit select{appearance:auto}#dd-edit select,#dd-edit input[type=text]{width:100%;max-width:100%}#dd-edit option{background:#fff;color:#222}#dd-edit option:disabled{color:#999}" +
		"#dd-edit .dd-add{margin:8px 0 4px}#dd-edit .dd-none{padding:8px 0;opacity:.7}" +
		"#dd-edit .dd-per{display:flex;flex-wrap:wrap;align-items:center;gap:10px;padding:8px 0;border-top:1px solid rgba(128,128,128,.25)}#dd-edit .dd-per input{width:64px}#dd-edit .dd-text select{width:auto}" +
		"#dd-edit .dd-hint{margin-left:auto;text-align:right;font-size:14px}" +
		"#dd-edit .dd-note{padding:4px 0 8px;color:#c9302c}#dd-edit .dd-foot{display:flex;flex-wrap:wrap;gap:8px}";
	document.head.appendChild(css);

	function soon() { if (!timer) timer = setTimeout(function () { timer = null; try { draw(); } catch (e) { /* the stock dials stay */ } }, 200); }
	// The theme rebuilds the Dashboard by itself and when the window changes size.
	new MutationObserver(soon).observe(document.documentElement, { childList: true, subtree: true });
	window.addEventListener("resize", soon);
	setInterval(function () { if (!document.hidden && Date.now() - asked > 55000 && find()) load(); }, 60000);
	soon();
})();
/* END drive-dials */
