# Совместная разработка Emberwatch

Разрабатываем и проверяем только **«Основной режим» на Frontier**. Его внутренний идентификатор — `arcade_horde`, идентификатор карты — `frontier`. Оба значения и название для интерфейса заданы в [scenes/main_mode.gd](scenes/main_mode.gd).

## Первый запуск

У каждого участника своя копия проекта и свой аккаунт GitHub. Если копии ещё нет, выполни

```sh
git clone https://github.com/hjj96/emberwatch-godot.git
cd emberwatch-godot
git config --local pull.ff only
```

Открой корень репозитория в Codex и импортируй `project.godot` в Godot 4.8 stable. Нужные для игры ассеты уже в Git. Папку `.godot/` создаёт редактор. Шаблоны экспорта нужны для сборки дистрибутива. Не копируй чужие настройки, каталоги кэша и файлы авторизации.

## Одна задача — одна ветка

В [Issues](https://github.com/hjj96/emberwatch-godot/issues) зафиксируйте цель, исполнителя, общие файлы и способ проверки. Сверьтесь с [открытыми PR](https://github.com/hjj96/emberwatch-godot/pulls). Для пересекающихся изменений договоритесь, кто первым меняет общий файл. Решения из отдельных чатов переносите в задачу или PR.

При чистом рабочем каталоге начни от текущей версии на GitHub. Замени пример имени ветки своим.

```sh
git status -sb
git fetch origin
git switch --no-track -c ilyahero/tower-range origin/main
```

Если в каталоге уже идёт другая задача, заверши её или используй отдельный git worktree. Для нескольких задач на разных ПК достаточно независимых копий.

## Проверки из корня

Подставь путь к Godot вместо `godot`, если программа отсутствует в PATH. В Windows для вывода в терминал подходит исполняемый файл с суффиксом `_console.exe`.

```sh
godot --headless --editor --import --path .
godot --headless --path . -- --verify
git status -sb
```

В базовом тесте проверь строку `MAIN Frontier` с `ok=true`. Флаги `--verify`, `--verify-title-menu` и `--verify-live` запускают одну проверку. Она проходит из главного меню в первый бой на Frontier, проверяет перезапуск через Backspace и возврат в меню через Esc. Проверь ошибки в логе даже при нулевом коде выхода.

Для профильной проверки подставь в команду нужное имя скрипта из таблицы.

```sh
godot --headless --path . --script res://tests/verify_arcade_horde.gd
```

| Область | Скрипты в `tests/` |
| --- | --- |
| Запуск и игровой процесс | `verify_mode_parity.gd`, `verify_arcade_horde.gd` |
| F3, камера, повторные встречи с вождём | `verify_engineering_panel.gd`, `verify_arcade_endless.gd` |
| Враги, выбор целей и прорыв стен | `verify_mob_combat.gd`, `verify_arcade_targets.gd`, `verify_arcade_fences.gd`, `verify_arcade_fronts.gd` |
| Строительство, монеты, ремонт и разборка | `verify_arcade_economy.gd`, `verify_building_focus.gd` |
| Опыт, карточки и усиления | `verify_hero_experience.gd`, `verify_xp_workbench.gd`, `verify_xp_towers.gd` |
| Кузница и огонь орудий | `verify_tower_forge.gd`, `verify_battle_forge.gd`, `verify_arcade_volley.gd` |

Для изменения картинки, управления или производительности дополнительно запусти игру с графикой. В меню нажми «Основной режим». Игра должна сразу открыть Frontier, без выбора карты. Отдельно проверь доступность кузницы и настроек графики. Для нового ресурса проверь регистр букв в путях и добавь связанные файлы импорта и UID.

Для замера времени кадра на Frontier с 150 противниками и четырьмя баллистами запусти

```sh
godot --path . --windowed --resolution 1440x810 --disable-vsync --script res://tests/verify_arcade_frame.gd
```

## Передача работы

Добавь нужные файлы поимённо через `git add`. Проверь `git diff --cached` и `git diff --cached --check`. После коммита выполни `git fetch origin`, проверь `git log --oneline HEAD..origin/main`. Если база изменилась, объедини её со своей веткой через `git merge origin/main` и повтори тесты. При конфликте модели выбери исходник вместе с автором.

Отправь ветку через `git push -u origin HEAD`. Если локальный Git запросит вход, используй свой аккаунт. Доступ приложения GitHub в Codex проверяется отдельно. Открой PR в `main` и свяжи его с задачей. Не передавай пароли и токены через чат.

Для задач от @ILYAhero действует постоянное согласование. После успешных проверок сразу объединяй свой PR с `main`, если в задаче не указано иное. В остальных случаях попроси второго участника проверить результат и дождись согласования.

После объединения каждый обновляет свою чистую локальную `main`.

```sh
git switch main
git pull --ff-only origin main
```

При расхождении истории остановись и проверь локальные коммиты. Не применяй принудительный сброс. Новую задачу начинай в новой ветке.
