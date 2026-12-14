class_name FlagRenderer
extends RefCounted
## Genera texturas de banderas procedimentales basadas en códigos de país.
## Usado como fallback cuando no hay archivos de imagen.
## También puede cargar imágenes reales desde res://Data/Flags/

static var _cache: Dictionary = {}


static func get_flag_texture(country_code: String) -> Texture2D:
	if _cache.has(country_code):
		return _cache[country_code]

	# Intentar cargar imagen real desde Data/Flags/
	var tex = _load_flag_image(country_code)
	if tex:
		_cache[country_code] = tex
		return tex

	# Fallback: generar procedimental
	var data = _get_flag_data(country_code)
	if not data:
		return _create_placeholder(country_code)

	var img = Image.create(400, 260, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var colors = data.get("colors", [])
	var horizontal = data.get("horizontal", true)
	var special = data.get("special", "")

	if special == "uk":
		_draw_uk_flag(img)
	elif special == "ch":
		_draw_swiss_flag(img)
	elif special == "ca":
		_draw_canada_flag(img)
	elif special == "br":
		_draw_brazil_flag(img)
	elif special == "us":
		_draw_us_flag(img)
	elif special == "jp":
		_draw_japan_flag(img)
	elif special == "cn":
		_draw_china_flag(img)
	elif special == "kr":
		_draw_korea_flag(img)
	elif special == "in":
		_draw_india_flag(img)
	elif special == "za":
		_draw_south_africa_flag(img)
	else:
		_draw_tricolor(img, colors, horizontal)

	tex = ImageTexture.create_from_image(img)
	_cache[country_code] = tex
	return tex


static func _load_flag_image(country_code: String) -> Texture2D:
	## Buscar archivo de imagen en Data/Flags/ (solo nombres en español)
	var possible_names: Array = []

	# 1. Nombre exacto en español con acentos y espacios (como están los archivos del usuario)
	var name_es_exact := _country_name_es_exact(country_code)
	if name_es_exact != country_code:
		possible_names.append(name_es_exact)

	# 2. Código ISO (funciona para español e inglés)
	possible_names.append(country_code.to_lower())
	possible_names.append(country_code.to_upper())

	# 3. Nombre en español normalizado (sin acentos, guiones bajos)
	possible_names.append(_country_name_es(country_code).to_lower())

	for name in possible_names:
		var path := "res://Data/Flags/%s.png" % name
		if ResourceLoader.exists(path):
			var tex = load(path)
			if tex:
				return tex
		# También probar .jpg/.jpeg/.webp
		for ext in ["jpg", "jpeg", "webp"]:
			path = "res://Data/Flags/%s.%s" % [name, ext]
			if ResourceLoader.exists(path):
				var tex = load(path)
				if tex:
					return tex

	return null


static func _country_name_es_exact(code: String) -> String:
	## Nombres en español EXACTOS como están en los archivos (con acentos y espacios)
	var names: Dictionary = {
		"es": "España", "fr": "Francia", "it": "Italia", "pt": "Portugal",
		"de": "Alemania", "gb": "Reino Unido", "uk": "Reino Unido",
		"us": "Estados Unidos", "ca": "Canadá", "mx": "México",
		"br": "Brasil", "ar": "Argentina", "cl": "Chile", "co": "Colombia",
		"pe": "Perú", "ve": "Venezuela", "uy": "Uruguay", "py": "Paraguay",
		"bo": "Bolivia", "ec": "Ecuador", "cr": "Costa Rica", "pa": "Panamá",
		"cu": "Cuba", "do": "República Dominicana", "pr": "Puerto Rico",
		"jp": "Japón", "cn": "China", "kr": "Corea del Sur", "kp": "Corea del Norte",
		"in": "India", "au": "Australia", "nz": "Nueva Zelanda",
		"za": "Sudáfrica", "eg": "Egipto", "ma": "Marruecos", "ng": "Nigeria",
		"ke": "Kenia", "et": "Etiopía", "gh": "Ghana", "tz": "Tanzania",
		"ru": "Rusia", "tr": "Turquía", "sa": "Arabia Saudí", "ir": "Irán",
		"il": "Israel", "iq": "Irak", "af": "Afganistán", "pk": "Pakistán",
		"bd": "Bangladés", "th": "Tailandia", "vn": "Vietnam", "ph": "Filipinas",
		"id": "Indonesia", "my": "Malasia", "sg": "Singapur", "tw": "Taiwán",
		"hk": "Hong Kong", "mo": "Macao", "ch": "Suiza", "at": "Austria",
		"be": "Bélgica", "nl": "Países Bajos", "pl": "Polonia", "cz": "República Checa",
		"sk": "Eslovaquia", "hu": "Hungría", "ro": "Rumania", "bg": "Bulgaria",
		"hr": "Croacia", "rs": "Serbia", "si": "Eslovenia", "ba": "Bosnia y Herzegovina",
		"me": "Montenegro", "mk": "Macedonia del Norte", "al": "Albania", "gr": "Grecia",
		"cy": "Chipre", "mt": "Malta", "ie": "Irlanda", "is": "Islandia",
		"no": "Noruega", "se": "Suecia", "fi": "Finlandia", "dk": "Dinamarca",
		"ee": "Estonia", "lv": "Letonia", "lt": "Lituania", "lu": "Luxemburgo",
		"ci": "Costa de Marfil", "cv": "Cabo Verde", "st": "Santo Tomé y Príncipe",
		"gt": "Guatemala", "fj": "Fiyi", "pg": "Papúa Nueva Guinea",
		"ni": "Nicaragua", "sv": "El Salvador", "hn": "Honduras",
		"bz": "Belice", "gy": "Guyana", "sr": "Surinam", "gf": "Guayana Francesa",
		"tt": "Trinidad y Tobago", "jm": "Jamaica", "bb": "Barbados",
		"lc": "Santa Lucía", "vc": "San Vicente y las Granadinas",
		"gd": "Granada", "kn": "San Cristóbal y Nieves",
		"dm": "Dominica", "ag": "Antigua y Barbuda",
		"bs": "Bahamas", "ht": "Haití"
	}
	return names.get(code, code)


static func _country_name_es(code: String) -> String:
	## Nombres en español para códigos ISO comunes
	var names: Dictionary = {
		"es": "espana", "fr": "francia", "it": "italia", "pt": "portugal",
		"de": "alemania", "gb": "reino_unido", "uk": "reino_unido",
		"us": "estados_unidos", "ca": "canada", "mx": "mexico",
		"br": "brasil", "ar": "argentina", "cl": "chile", "co": "colombia",
		"pe": "peru", "ve": "venezuela", "uy": "uruguay", "py": "paraguay",
		"bo": "bolivia", "ec": "ecuador", "cr": "costa_rica", "pa": "panama",
		"cu": "cuba", "do": "republica_dominicana", "pr": "puerto_rico",
		"jp": "japon", "cn": "china", "kr": "corea_del_sur", "kp": "corea_del_norte",
		"in": "india", "au": "australia", "nz": "nueva_zelanda",
		"za": "sudafrica", "eg": "egipto", "ma": "marruecos", "ng": "nigeria",
		"ke": "kenia", "et": "etiopia", "gh": "ghana", "tz": "tanzania",
		"ru": "rusia", "tr": "turquia", "sa": "arabia_saudita", "ir": "iran",
		"il": "israel", "iq": "irak", "af": "afganistan", "pk": "pakistan",
		"bd": "bangladesh", "th": "tailandia", "vn": "vietnam", "ph": "filipinas",
		"id": "indonesia", "my": "malasia", "sg": "singapur", "tw": "taiwan",
		"hk": "hong_kong", "mo": "macao", "ch": "suiza", "at": "austria",
		"be": "belgica", "nl": "paises_bajos", "pl": "polonia", "cz": "republica_checa",
		"sk": "eslovaquia", "hu": "hungria", "ro": "rumania", "bg": "bulgaria",
		"hr": "croacia", "rs": "serbia", "si": "eslovenia", "ba": "bosnia",
		"me": "montenegro", "mk": "macedonia", "al": "albania", "gr": "grecia",
		"cy": "chipre", "mt": "malta", "ie": "irlanda", "is": "islandia",
		"no": "noruega", "se": "suecia", "fi": "finlandia", "dk": "dinamarca",
		"ee": "estonia", "lv": "letonia", "lt": "lituania", "lu": "luxemburgo",
		"gt": "guatemala", "fj": "fiyi", "pg": "papua_nueva_guinea",
		"ni": "nicaragua", "sv": "el_salvador", "hn": "honduras",
		"bz": "belice", "gy": "guyana", "sr": "surinam", "gf": "guayana_francesa",
		"tt": "trinidad_y_tobago", "jm": "jamaica", "bb": "barbados",
		"lc": "santa_lucia", "vc": "san_vicente_y_las_granadinas",
		"gd": "granada", "kn": "san_cristobal_y_nieves",
		"dm": "dominica", "ag": "antigua_y_barbuda",
		"bs": "bahamas", "ht": "haiti"
	}
	return names.get(code, code)


static func _get_flag_data(code: String) -> Dictionary:
	var flags = {
		"es": { "colors": [Color("#AA151B"), Color("#F1BF00"), Color("#AA151B")], "horizontal": true },
		"fr": { "colors": [Color("#002395"), Color("#FFFFFF"), Color("#ED2939")], "horizontal": false },
		"it": { "colors": [Color("#009246"), Color("#FFFFFF"), Color("#CE2B37")], "horizontal": false },
		"de": { "colors": [Color("#000000"), Color("#DD0000"), Color("#FFCE00")], "horizontal": true },
		"gb": { "special": "uk" },
		"pt": { "colors": [Color("#006600"), Color("#FF0000")], "horizontal": true },
		"nl": { "colors": [Color("#AE1C28"), Color("#FFFFFF"), Color("#21468B")], "horizontal": true },
		"be": { "colors": [Color("#000000"), Color("#FDDA24"), Color("#EF3340")], "horizontal": false },
		"pl": { "colors": [Color("#FFFFFF"), Color("#DC143C")], "horizontal": true },
		"se": { "colors": [Color("#006AA7"), Color("#FECC00")], "horizontal": false },
		"no": { "colors": [Color("#EF2B2D"), Color("#FFFFFF"), Color("#002868")], "horizontal": false },
		"dk": { "colors": [Color("#C60C30"), Color("#FFFFFF")], "horizontal": false },
		"fi": { "colors": [Color("#002F6C"), Color("#FFFFFF")], "horizontal": false },
		"ch": { "special": "ch" },
		"at": { "colors": [Color("#ED2939"), Color("#FFFFFF"), Color("#ED2939")], "horizontal": true },
		"cz": { "colors": [Color("#FFFFFF"), Color("#D7141A")], "horizontal": true },
		"hu": { "colors": [Color("#CD2A3E"), Color("#FFFFFF"), Color("#007A33")], "horizontal": true },
		"gr": { "colors": [Color("#0D5EAF"), Color("#FFFFFF")], "horizontal": true },
		"ie": { "colors": [Color("#009A44"), Color("#FFFFFF"), Color("#FF883E")], "horizontal": false },
		"ro": { "colors": [Color("#002B7F"), Color("#FCD116"), Color("#CE1126")], "horizontal": false },
		"us": { "special": "us" },
		"ca": { "special": "ca" },
		"mx": { "colors": [Color("#006847"), Color("#FFFFFF"), Color("#CE1126")], "horizontal": false },
		"gt": { "colors": [Color("#0073CF"), Color("#FFFFFF"), Color("#0073CF")], "horizontal": false },
		"cr": { "colors": [Color("#00205B"), Color("#FFFFFF"), Color("#EF3340"), Color("#FFFFFF"), Color("#00205B")], "horizontal": true },
		"pa": { "colors": [Color("#FFFFFF"), Color("#00205B"), Color("#EF3340"), Color("#FFFFFF")], "horizontal": false },
		"br": { "special": "br" },
		"ar": { "colors": [Color("#75AADB"), Color("#FFFFFF"), Color("#75AADB")], "horizontal": true },
		"cl": { "colors": [Color("#FFFFFF"), Color("#D52B1E")], "horizontal": true },
		"co": { "colors": [Color("#FCD116"), Color("#003893"), Color("#CE1126")], "horizontal": true },
		"ve": { "colors": [Color("#FCD116"), Color("#003893"), Color("#CE1126")], "horizontal": true },
		"ec": { "colors": [Color("#FCD116"), Color("#003893"), Color("#CE1126")], "horizontal": true },
		"pe": { "colors": [Color("#D91023"), Color("#FFFFFF"), Color("#D91023")], "horizontal": false },
		"bo": { "colors": [Color("#DA291C"), Color("#F2E300"), Color("#007A33")], "horizontal": true },
		"uy": { "colors": [Color("#FFFFFF"), Color("#0050B8")], "horizontal": true },
		"py": { "colors": [Color("#D52B1E"), Color("#FFFFFF"), Color("#0038A8")], "horizontal": true },
		"jp": { "special": "jp" },
		"cn": { "special": "cn" },
		"kr": { "special": "kr" },
		"in": { "special": "in" },
		"th": { "colors": [Color("#A51931"), Color("#FFFFFF"), Color("#2D2A4A"), Color("#FFFFFF"), Color("#A51931")], "horizontal": true },
		"vn": { "colors": [Color("#DA251C"), Color("#FFCC00")], "horizontal": false },
		"my": { "colors": [Color("#FF0000"), Color("#FFFFFF")], "horizontal": true },
		"sg": { "colors": [Color("#EF3340"), Color("#FFFFFF")], "horizontal": true },
		"ph": { "colors": [Color("#0038A8"), Color("#FFFFFF"), Color("#CE1126"), Color("#FCD116")], "horizontal": false },
		"id": { "colors": [Color("#FF0000"), Color("#FFFFFF")], "horizontal": true },
		"pk": { "colors": [Color("#01411C"), Color("#FFFFFF")], "horizontal": false },
		"bd": { "colors": [Color("#006A4E"), Color("#F42A41")], "horizontal": false },
		"za": { "special": "za" },
		"eg": { "colors": [Color("#CE1126"), Color("#FFFFFF"), Color("#000000")], "horizontal": true },
		"ng": { "colors": [Color("#008751"), Color("#FFFFFF"), Color("#008751")], "horizontal": false },
		"ke": { "colors": [Color("#000000"), Color("#FFFFFF"), Color("#C8102E"), Color("#FFFFFF"), Color("#007A4D")], "horizontal": true },
		"gh": { "colors": [Color("#CE1126"), Color("#FCD116"), Color("#006B3F")], "horizontal": true },
		"et": { "colors": [Color("#006B3F"), Color("#FCD116"), Color("#CE1126")], "horizontal": true },
		"ma": { "colors": [Color("#C1272D"), Color("#00623F")], "horizontal": false },
		"tn": { "colors": [Color("#E70013"), Color("#FFFFFF")], "horizontal": false },
		"au": { "colors": [Color("#00008B"), Color("#FFFFFF"), Color("#FF0000")], "horizontal": false },
		"nz": { "colors": [Color("#00247D"), Color("#FFFFFF"), Color("#CE1126")], "horizontal": false },
		"fj": { "colors": [Color("#0065BD"), Color("#FFFFFF"), Color("#CE1126")], "horizontal": false },
		"pg": { "colors": [Color("#000000"), Color("#CE1126"), Color("#FFCC00")], "horizontal": false },
	}
	return flags.get(code, {})


static func _draw_uk_flag(img: Image) -> void:
	var w = img.get_width()
	var h = img.get_height()
	var blue = Color("#00247D")
	var red = Color("#CF142B")
	var white = Color.WHITE

	# Fill blue background
	for x in range(w):
		for y in range(h):
			img.set_pixel(x, y, blue)

	# St George's Cross (red cross) - vertical and horizontal
	var cross_w = max(1, int(w / 15))
	var mid_x = int(w / 2)
	var mid_y = int(h / 2)
	for x in range(mid_x - int(cross_w / 2), mid_x + int(cross_w / 2) + 1):
		for y in range(h):
			if x >= 0 and x < w:
				img.set_pixel(x, y, red)
	for y in range(mid_y - int(cross_w / 2), mid_y + int(cross_w / 2) + 1):
		for x in range(w):
			if y >= 0 and y < h:
				img.set_pixel(x, y, red)

	# St Andrew's Cross (white saltire) - simplified diagonal white stripes
	var saltire_w = max(1, int(w / 20))
	for x in range(w):
		for y in range(h):
			# Diagonal from top-left to bottom-right
			var d1 = abs(int(x * h) - int(y * w))
			if d1 < saltire_w * h:
				img.set_pixel(x, y, white)
			# Diagonal from top-right to bottom-left
			var d2 = abs(int(x * h) + int(y * w) - int(w * h))
			if d2 < saltire_w * h:
				img.set_pixel(x, y, white)

	# St Patrick's Cross (red saltire) - simplified diagonal red stripes (offset)
	var red_saltire_w = max(1, int(w / 30))
	var offset = int(w / 30)
	for x in range(w):
		for y in range(h):
			# Offset diagonals for St Patrick
			var d3 = abs(int(x * h) - int(y * w) - offset * h)
			if d3 < red_saltire_w * h:
				img.set_pixel(x, y, red)
			var d4 = abs(int(x * h) + int(y * w) - int(w * h) + offset * h)
			if d4 < red_saltire_w * h:
				img.set_pixel(x, y, red)


static func _draw_tricolor(img: Image, colors: Array, horizontal: bool) -> void:
	var w = img.get_width()
	var h = img.get_height()
	var n = colors.size()

	if horizontal:
		var band_h = int(h / n)
		for i in range(n):
			var y_start = i * band_h
			var y_end = (i + 1) * band_h
			for y in range(y_start, y_end):
				for x in range(w):
					img.set_pixel(x, y, colors[i])
	else:
		var band_w = int(w / n)
		for i in range(n):
			var x_start = i * band_w
			var x_end = (i + 1) * band_w
			for x in range(x_start, x_end):
				for y in range(h):
					img.set_pixel(x, y, colors[i])


static func _draw_swiss_flag(img: Image) -> void:
	var w = img.get_width()
	var h = img.get_height()
	img.fill(Color("#FF0000"))
	# Cruz blanca centrada
	var cross_size = int(min(w, h) / 5)
	var cx = int(w / 2)
	var cy = int(h / 2)
	for x in range(cx - cross_size, cx + cross_size):
		for y in range(h):
			if x >= 0 and x < w:
				img.set_pixel(x, y, Color.WHITE)
	for y in range(cy - cross_size, cy + cross_size):
		for x in range(w):
			if y >= 0 and y < h:
				img.set_pixel(x, y, Color.WHITE)


static func _draw_canada_flag(img: Image) -> void:
	var w = img.get_width()
	var h = img.get_height()
	var red = Color("#FF0000")
	var white = Color.WHITE

	# Franjas rojas laterales (1/4 cada lado)
	var side_w = int(w / 4)
	for x in range(side_w):
		for y in range(h):
			img.set_pixel(x, y, red)
	for x in range(w - side_w, w):
		for y in range(h):
			img.set_pixel(x, y, red)

	# Centro blanco
	for x in range(side_w, w - side_w):
		for y in range(h):
			img.set_pixel(x, y, white)

	# Hoja de arce simplificada (rojo en el centro)
	var cx = int(w / 2)
	var cy = int(h / 2)
	var size = int(min(w, h) / 4)
	for x in range(cx - size, cx + size):
		for y in range(cy - size, cy + size):
			if x >= 0 and x < w and y >= 0 and y < h:
				# Forma simple de hoja
				var dx = abs(x - cx) / float(size)
				var dy = abs(y - cy) / float(size)
				if dx + dy < 1.0:
					img.set_pixel(x, y, red)


static func _draw_brazil_flag(img: Image) -> void:
	var w = img.get_width()
	var h = img.get_height()
	var green = Color("#009B3A")
	var yellow = Color("#FEDD00")
	var blue = Color("#002776")

	img.fill(green)

	# Rombo amarillo
	var cx = int(w / 2)
	var cy = int(h / 2)
	var rhombus_w = int(w * 0.7)
	var rhombus_h = int(h * 0.7)
	for x in range(w):
		for y in range(h):
			var dx = abs(x - cx) / float(rhombus_w / 2)
			var dy = abs(y - cy) / float(rhombus_h / 2)
			if dx + dy <= 1.0:
				img.set_pixel(x, y, yellow)

	# Círculo azul en el centro
	var circle_r = int(min(w, h) / 7)
	for x in range(cx - circle_r, cx + circle_r):
		for y in range(cy - circle_r, cy + circle_r):
			if x >= 0 and x < w and y >= 0 and y < h:
				var dx = x - cx
				var dy = y - cy
				if dx * dx + dy * dy <= circle_r * circle_r:
					img.set_pixel(x, y, blue)


static func _draw_us_flag(img: Image) -> void:
	var w = img.get_width()
	var h = img.get_height()
	var red = Color("#B22234")
	var white = Color.WHITE
	var blue = Color("#3C3B6E")

	# 13 franjas
	var stripe_h = int(h / 13)
	for i in range(13):
		var y_start = i * stripe_h
		var y_end = (i + 1) * stripe_h
		var c = red if i % 2 == 0 else white
		for y in range(y_start, y_end):
			for x in range(w):
				img.set_pixel(x, y, c)

	# Cantón azul (7 franjas de alto, 2/5 de ancho)
	var canton_h = 7 * stripe_h
	var canton_w = int(w * 0.4)
	for x in range(canton_w):
		for y in range(canton_h):
			img.set_pixel(x, y, blue)

	# 50 estrellas (simplificadas como puntos blancos)
	var star_rows = 9
	var star_cols = 11
	for row in range(star_rows):
		for col in range(star_cols):
			if (row + col) % 2 == 0 and row * star_cols + col < 50:
				var sx = int(canton_w * (col + 1) / (star_cols + 1))
				var sy = int(canton_h * (row + 1) / (star_rows + 1))
				for x in range(max(0, sx - 2), min(canton_w, sx + 3)):
					for y in range(max(0, sy - 2), min(canton_h, sy + 3)):
						img.set_pixel(x, y, white)


static func _draw_japan_flag(img: Image) -> void:
	var w = img.get_width()
	var h = img.get_height()
	img.fill(Color.WHITE)
	var red = Color("#BC002D")
	var cx = int(w / 2)
	var cy = int(h / 2)
	var r = int(min(w, h) / 5)
	for x in range(cx - r, cx + r):
		for y in range(cy - r, cy + r):
			if x >= 0 and x < w and y >= 0 and y < h:
				var dx = x - cx
				var dy = y - cy
				if dx * dx + dy * dy <= r * r:
					img.set_pixel(x, y, red)


static func _draw_china_flag(img: Image) -> void:
	var w = img.get_width()
	var h = img.get_height()
	img.fill(Color("#DE2910"))
	var yellow = Color("#FFDE00")
	# Estrella grande
	_draw_star(img, int(w * 0.15), int(h * 0.2), int(min(w, h) * 0.12), yellow)
	# 4 estrellas pequeñas
	var positions = [
		Vector2(int(w * 0.3), int(h * 0.1)),
		Vector2(int(w * 0.35), int(h * 0.2)),
		Vector2(int(w * 0.35), int(h * 0.35)),
		Vector2(int(w * 0.3), int(h * 0.45)),
	]
	for pos in positions:
		_draw_star(img, pos.x, pos.y, int(min(w, h) * 0.05), yellow)


static func _draw_korea_flag(img: Image) -> void:
	var w = img.get_width()
	var h = img.get_height()
	img.fill(Color.WHITE)
	# Taegeuk (yin-yang)
	var cx = int(w / 2)
	var cy = int(h / 2)
	var r = int(min(w, h) / 4)
	var red = Color("#C60C30")
	var blue = Color("#003478")

	# Half circles
	for x in range(cx - r, cx + r):
		for y in range(cy - r, cy + r):
			if x >= 0 and x < w and y >= 0 and y < h:
				var dx = x - cx
				var dy = y - cy
				if dx * dx + dy * dy <= r * r:
					if dy < 0:
						img.set_pixel(x, y, red)
					else:
						img.set_pixel(x, y, blue)

	# 4 trigramas (simplificados como barras)
	var black = Color.BLACK
	var trigram_pos = [
		Vector2(int(w * 0.1), int(h * 0.15)),
		Vector2(int(w * 0.1), int(h * 0.35)),
		Vector2(int(w * 0.85), int(h * 0.15)),
		Vector2(int(w * 0.85), int(h * 0.35)),
	]
	for pos in trigram_pos:
		for i in range(3):
			var y = pos.y + i * 12
			for x in range(pos.x, pos.x + 30):
				if x < w and y < h:
					img.set_pixel(x, y, black)


static func _draw_india_flag(img: Image) -> void:
	var w = img.get_width()
	var h = img.get_height()
	var saffron = Color("#FF9933")
	var white = Color.WHITE
	var green = Color("#138808")
	var blue = Color("#000080")

	# 3 franjas horizontales
	var band_h = int(h / 3)
	var colors = [saffron, white, green]
	for i in range(colors.size()):
		var c = colors[i]
		var y_start = i * band_h
		var y_end = (i + 1) * band_h
		for y in range(y_start, y_end):
			for x in range(w):
				img.set_pixel(x, y, c)

	# Ashoka Chakra (rueda azul de 24 radios)
	var cx = int(w / 2)
	var cy = int(h / 2)
	var r = int(min(w, h) / 8)
	for x in range(cx - r, cx + r):
		for y in range(cy - r, cy + r):
			if x >= 0 and x < w and y >= 0 and y < h:
				var dx = x - cx
				var dy = y - cy
				var dist = sqrt(float(dx * dx + dy * dy))
				if dist <= r and dist >= r * 0.7:
					img.set_pixel(x, y, blue)


static func _draw_south_africa_flag(img: Image) -> void:
	var w = img.get_width()
	var h = img.get_height()
	var colors = [
		Color("#000000"), Color("#FFB81C"), Color("#007A4D"),
		Color("#FFFFFF"), Color("#DE3831"), Color("#002395")
	]
	# Diseño en Y simplificado
	for x in range(w):
		for y in range(h):
			var t = float(x) / w
			var u = float(y) / h
			if t < 0.3:
				img.set_pixel(x, y, colors[0])
			elif t < 0.4:
				img.set_pixel(x, y, colors[1])
			elif t < 0.5:
				img.set_pixel(x, y, colors[2])
			elif t < 0.6:
				img.set_pixel(x, y, colors[3])
			elif t < 0.7:
				img.set_pixel(x, y, colors[4])
			else:
				img.set_pixel(x, y, colors[5])


static func _draw_star(img: Image, cx: float, cy: float, r: float, color: Color) -> void:
	var w = img.get_width()
	var h = img.get_height()
	for i in range(5):
		var angle = -PI / 2 + i * 2 * PI / 5
		var x1 = cx + r * cos(angle)
		var y1 = cy + r * sin(angle)
		var angle2 = -PI / 2 + (i + 2) * 2 * PI / 5
		var x2 = cx + r * 0.4 * cos(angle2)
		var y2 = cy + r * 0.4 * sin(angle2)
		# Dibujar línea simple
		_draw_line(img, x1, y1, x2, y2, color)


static func _draw_line(img: Image, x1: float, y1: float, x2: float, y2: float, color: Color) -> void:
	var w = img.get_width()
	var h = img.get_height()
	var steps = max(abs(int(x2 - x1)), abs(int(y2 - y1)))
	if steps == 0:
		return
	for i in range(steps + 1):
		var t = float(i) / steps
		var x = int(x1 + (x2 - x1) * t)
		var y = int(y1 + (y2 - y1) * t)
		if x >= 0 and x < w and y >= 0 and y < h:
			img.set_pixel(x, y, color)


static func _create_placeholder(code: String) -> Texture2D:
	var img = Image.create(200, 130, false, Image.FORMAT_RGBA8)
	img.fill(Color("#37474F"))
	var tex = ImageTexture.create_from_image(img)
	_cache[code] = tex
	return tex
