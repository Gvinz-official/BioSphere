extends TestCase


func test_all_locales_have_identical_key_sets() -> void:
	var reference := LocalizationManager.load_table("en")
	check(not reference.is_empty(), "en table loads")
	for code in SettingsManager.SUPPORTED_LOCALES:
		var table := LocalizationManager.load_table(code)
		for key: String in reference:
			check(table.has(key), "[%s] missing key '%s'" % [code, key])
		for key: String in table:
			check(reference.has(key), "[%s] extra key '%s' not in en" % [code, key])


func test_values_are_non_empty_strings() -> void:
	for code in SettingsManager.SUPPORTED_LOCALES:
		var table := LocalizationManager.load_table(code)
		for key: String in table:
			var v: Variant = table[key]
			check(typeof(v) == TYPE_STRING, "[%s] '%s' must be a string" % [code, key])
			# Separators may legitimately be empty; everything else must have text.
			if not key.begins_with("num.suffix_separator"):
				check(not str(v).is_empty(), "[%s] '%s' is empty" % [code, key])


func test_translation_server_switches_locale() -> void:
	var previous := TranslationServer.get_locale()
	TranslationServer.set_locale("ru")
	check_eq(str(TranslationServer.translate("menu.quit")), "Выход")
	TranslationServer.set_locale("en")
	check_eq(str(TranslationServer.translate("menu.quit")), "Quit")
	TranslationServer.set_locale(previous)


func test_number_style_follows_locale() -> void:
	var previous := TranslationServer.get_locale()
	TranslationServer.set_locale("ru")
	check_eq(LocalizationManager.format_number(BigNumber.from_float(1500.0)), "1,50 тыс.")
	TranslationServer.set_locale("en")
	check_eq(LocalizationManager.format_number(BigNumber.from_float(1500.0)), "1.50K")
	TranslationServer.set_locale(previous)
