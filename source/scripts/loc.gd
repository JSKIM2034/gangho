extends RefCounted
# 화면에 그리는 순간 번역한다. 게임 규칙과 저장 파일은 한국어 그대로 둔다.
# 1) 문장 전체가 번역표에 있으면 그대로
# 2) %s, %d 자리가 있는 문장 틀과 맞으면, 빈칸에 들어간 말도 번역해서 채운다
# 3) 그래도 없으면 문단(\n\n) → 줄(\n) 단위로 나눠서 다시 찾는다

var lang := "ko"
var table := {}
var templates := []  # [{"re": RegEx, "tgt": String}]
var glossary := []   # 짧은 낱말 [ko, 번역], 긴 것부터
var names := {}
var surnames := []
var cache := {}
var _ph: RegEx

func set_lang(l: String) -> void:
	lang = l
	cache.clear()
	table = {}
	templates = []
	glossary = []
	if l == "ko":
		return
	var raw = FileAccess.get_file_as_string("res://i18n/%s.json" % l)
	var data = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		lang = "ko"
		return
	table = data
	names = JSON.parse_string(FileAccess.get_file_as_string("res://i18n/names.json"))
	surnames = names.surname.keys()
	surnames.sort_custom(func(a, b): return a.length() > b.length())
	_ph = RegEx.new()
	_ph.compile("%[+]?(?:\\.\\d)?[sdf]")
	var tpls = []
	for ko in table:
		var k: String = ko
		if _ph.search(k.replace("%%", "")) != null:
			tpls.append(k)
		elif k.length() <= 10:
			glossary.append([k, table[k]])
	# 글자가 많이 고정된 틀부터 (더 구체적인 것이 먼저 맞도록)
	tpls.sort_custom(func(a, b): return _fixed_len(a) > _fixed_len(b))
	for k in tpls:
		var re = RegEx.new()
		if re.compile(_to_regex(k)) == OK:
			templates.append({"re": re, "tgt": table[k]})
	glossary.sort_custom(func(a, b): return a[0].length() > b[0].length())

func _fixed_len(k: String) -> int:
	return _ph.sub(k, "", true).length()

func _to_regex(k: String) -> String:
	var out = "^"
	var i = 0
	while i < k.length():
		var c = k[i]
		if c == "%" and i + 1 < k.length():
			var rest = k.substr(i)
			if rest.begins_with("%%"):
				out += "%"
				i += 2
				continue
			if rest.begins_with("%+d"):
				out += "([+-]?\\d+)"
				i += 3
				continue
			if rest.begins_with("%.1f"):
				out += "(-?\\d+(?:\\.\\d+)?)"
				i += 4
				continue
			if rest.begins_with("%d"):
				out += "(-?\\d+)"
				i += 2
				continue
			if rest.begins_with("%s"):
				out += "([^\\n]+?)"
				i += 2
				continue
		if "\\^$.|?*+()[]{}".contains(c):
			out += "\\" + c
		else:
			out += c
		i += 1
	return out + "$"

func t(text: String) -> String:
	if lang == "ko" or text == "":
		return text
	if cache.has(text):
		return cache[text]
	var r = _whole(text)
	if r == null:
		var paras = text.split("\n\n")
		if paras.size() > 1:
			var outp = []
			for p in paras:
				outp.append(_lines(p))
			r = "\n\n".join(outp)
		else:
			r = _lines(text)
	cache[text] = r
	return r

func _lines(p: String) -> String:
	var w = _whole(p)
	if w != null:
		return w
	var ls = p.split("\n")
	if ls.size() == 1:
		return _arg(p)
	var out = []
	for l in ls:
		var x = _whole(l)
		out.append(x if x != null else _arg(l))
	return "\n".join(out)

func _whole(s: String):
	if table.has(s):
		return table[s]
	var nm = name(s)
	if nm != "":
		return nm
	for tp in templates:
		var m: RegExMatch = tp.re.search(s)
		if m == null:
			continue
		var args = []
		for gi in range(1, m.get_group_count() + 1):
			args.append(_arg(m.get_string(gi)))
		return _fill(tp.tgt, args)
	return null

# 빈칸에 들어간 말 번역: 숫자 → 그대로, 이름 → 이름표, 문장 → 다시 번역, 그 밖엔 낱말 바꾸기
func _arg(a: String) -> String:
	if a.is_valid_int() or a.is_valid_float():
		return a
	if table.has(a):
		return table[a]
	var nm = name(a)
	if nm != "":
		return nm
	for tp in templates:
		var m: RegExMatch = tp.re.search(a)
		if m != null:
			var args = []
			for gi in range(1, m.get_group_count() + 1):
				args.append(_arg(m.get_string(gi)))
			return _fill(tp.tgt, args)
	var out = a
	for g in glossary:
		if out.contains(g[0]):
			out = out.replace(g[0], g[1])
	return out

func _fill(tgt: String, args: Array) -> String:
	var out = ""
	var i = 0
	var n = 0
	while i < tgt.length():
		var rest = tgt.substr(i)
		if rest.begins_with("%%"):
			out += "%"
			i += 2
			continue
		var m = _ph.search(rest)
		if m != null and m.get_start() == 0:
			out += str(args[n]) if n < args.size() else ""
			n += 1
			i += m.get_end()
			continue
		out += tgt[i]
		i += 1
	return out

# 사람 이름 (성 + 이름). 아니면 빈 문자열
func name(s: String) -> String:
	if lang == "ko" or names.is_empty():
		return ""
	var idx = 0 if lang == "en" else 1
	if names.full.has(s):
		return names.full[s][idx]
	for sn in surnames:
		if s.begins_with(sn) and s.length() > sn.length():
			var gv = s.substr(sn.length())
			if names.given.has(gv):
				var a = names.surname[sn][idx]
				var b = names.given[gv][idx]
				return (a + " " + b) if lang == "en" else (a + b)
	return ""
