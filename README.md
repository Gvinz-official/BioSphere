# BIOSPHERE

Одиночная incremental-игра: от одного атома в пустоте до планеты, жизни, цивилизации и Вселенной.
Полный дизайн — в [docs/GDD.md](docs/GDD.md).

**Движок:** Godot 4.5 (рендерер Mobile), типизированный GDScript.
**Платформы:** Windows и Linux, затем Android.

## Статус

Этап 0 — технический фундамент (GDD §20):

- [x] Проект Godot 4.5, рендерер Mobile, структура каталогов (§16.2)
- [x] Типизированный GDScript: необъявленный тип переменной — ошибка компиляции
- [x] Данные контента в JSON с валидацией (§16.4)
- [x] `BigNumber` и форматирование чисел с учётом локали (§16.5)
- [x] Сохранения: 3 слота, атомарная запись, резервная копия, контрольная сумма, миграции схемы, автосохранение (§17)
- [x] Проверка офлайн-времени с защитой от перевода часов (§9.3)
- [x] Настройки: громкость музыки и эффектов, масштаб интерфейса, отключение эффектов, язык (§14.3)
- [x] Локализация RU/EN (§15)
- [x] Навигация: загрузка → главное меню → игровая сцена
- [x] Экспорт Windows и Linux (пресеты, CI)

## Запуск

Откройте папку проекта в Godot 4.5 и нажмите F5.

## Тесты

```bash
GODOT=/path/to/godot tools/run_tests.sh
```

Раннер (`tests/test_runner.tscn`) находит все файлы `*_test.gd` в `tests/unit` и `tests/integration`.
Каждый метод `test_*` запускается отдельно. Если есть падения, раннер завершается с кодом 1.

## Сборка

Нужны шаблоны экспорта Godot 4.5.

```bash
godot --headless --path . --export-release "Linux" build/linux/biosphere.x86_64
```

```bash
godot --headless --path . --export-release "Windows Desktop" build/windows/biosphere.exe
```

CI (`.github/workflows/ci.yml`) прогоняет тесты на каждый push. Сборки для обеих платформ он собирает на `main` и при ручном запуске.

## Структура

| Путь | Назначение |
|---|---|
| `autoload/` | Синглтоны: `GameState`, `SaveManager`, `SettingsManager`, `LocalizationManager`, `AudioManager`, `TimeManager`, `ContentDB` |
| `scripts/core/` | Чистая логика без сцен: `BigNumber`, `NumberFormatter`, `SaveStorage`, `SaveMigrator`, `ContentValidator`, `SceneRouter` |
| `scripts/offline/` | `TimeRecord`, `TimeValidator` |
| `scenes/` | Сцены и UI. UI только отображает состояние и отправляет команды, бизнес-логики в нём нет |
| `data/` | Контент (эпохи, ресурсы, узлы исследований) и таблицы локализации |
| `tests/` | Юнит- и интеграционные тесты |
