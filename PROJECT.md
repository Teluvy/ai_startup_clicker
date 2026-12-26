# AI Startup Clicker — документация проекта

Godot 4 · idle/clicker · тема `themes/ai_startup/`

Цель этого файла: быстро восстановить контекст при доработке, **не читая весь код заново**.

---

## Структура

```
ai-startup-clicker/
├── project.godot
├── PROJECT.md                 ← этот файл
├── scenes/
│   ├── main.tscn              # главный экран
│   ├── upgrade_item.tscn
│   └── floating_text.tscn
├── scripts/
│   ├── main.gd                # UI, клики, панели, мини-игры
│   ├── game_manager.gd        # экономика, сейв, рынок, престиж, навыки
│   ├── office_manager.gd      # фон, спрайты офиса, drag-admin, грамоты
│   ├── save_system.gd         # user:// save
│   ├── upgrade_item.gd
│   ├── floating_text.gd
│   └── number_formatter.gd
└── themes/ai_startup/
	├── theme_config.json      # ВСЕ данные темы
	└── sprites/
		├── bg/                # фоны garage/coworking/office/skyscraper
		├── characters/        # junior/middle/.../claude/pose_0..3.png
		├── achievements/      # грамоты bronze/silver/gold/diamond/royal
		└── ui/xp_icon.png     # иконка XP (можно заменить)
```

Сейвы: `user://` через `SaveSystem` + `user://office_layout_override.json` (позиции после Admin).

---

## Ключевые системы

### Клики и доход
- Клик по всему экрану (`main.gd` → `gm.perform_click()`), модалки блокируют клик.
- `get_click_value()` / `get_auto_income_per_sec()` учитывают апгрейды, временные баффы идей и **престиж-множители**.

### Офис (`office_manager.gd`)
- Слои: `BackgroundTexture`, `ItemsLayer` (персонажи/апгрейды/грамоты), `DecorLayer`.
- Позиции **нормализованные 0..1**, центр спрайта: `position = size * n - sprite/2`.
- Позы: массив `poses` в `office_layout`, цикл в `_process`.
- **Комнаты** `dev` / `infra` / `management` — фильтр `item_room` + вкладки сверху.
- Фон: авто по tier **или** `manual_bg_override` из настроек (`gm.settings.manual_bg`).

### Admin (расстановка)
- Открывается из **⚙️ Настройки → Admin**.
- Режим `set_admin_drag_mode(true)`: персонажи + **декор текущей комнаты** + грамоты.
- **Сохранить** → подтверждение → пишет `user://theme_config.json` (и `res://` если доступен) + legacy override.
- При старте `game_manager` грузит `user://theme_config.json`, если есть, иначе `res://themes/.../theme_config.json`.
- **Отменить** → откат к снимку сессии (`begin_admin_session` / `cancel_admin_session`).

### Апгрейды / декор
- Каталог покупки: `theme_config.json` → `decor_items`.
- **Декор по комнатам**: `rooms[].decor_items` (свои id, position, scale, z).
- При смене комнаты `_sync_decor` показывает только декор этой комнаты (если куплен).
- `office_item` id → ключ в `office_layout` (спрайт + x/y/scale/poses/room).

### Версия
- `project.godot` → `application/config/version`
- В настройках внизу: `ProjectSettings.get_setting("application/config/version")`.

### Биржа идей
- `ideas` в JSON, временные множители `temp_click_multiplier` / `temp_auto_multiplier`.

### Проекты
- `projects`, прогресс = 30% автодохода, claim награды.

### Рынок «Инвестиции»
- `market_stocks` в JSON (тикер, base_price, volatility).
- Тик каждые ~30 с (`_tick_market`), история до 20 точек, портфель в сейве.
- UI: `_fill_investments` в `main.gd`.

### Грамоты (achievements)
- Пороги по `total_earned` (1M / 100M / 1B / 100B / 1T).
- Спрайты на стене; позиции в `wall_position` **и** в layout override после перетаскивания в Admin.
- Баннер через `_on_ach_banner`.

### Престиж
- С 1M `total_earned`: `XP = floor(sqrt(total_earned / 1e6))`.
- Сброс: ресурс, апгрейды, декор, портфель, проекты.
- Сохраняется: XP, навыки, грамоты, настройки.

### Дерево навыков
- 4 ветки × 4 уровня в `skills_def` (код или JSON `skills`).
- XP **показывается только** на экране «Навыки» (не на главном).
- Иконка XP: `theme_config.json` → `"xp_icon": "res://themes/ai_startup/sprites/ui/xp_icon.png"` — **замени файл** или путь.

---

## UI-навигация

| Место | Элементы |
|--------|----------|
| TopBar | Название темы · баланс · **⚙️ настройки** |
| Вкладки комнат | Разработка / Инфра (DevOps) / Менеджмент (PM) |
| Низ ряд 1 | Улучшения · Декор · Инвестиции |
| Низ ряд 2 | Проекты · Идеи · Навыки |

Admin **не** на нижней панели — только из настроек.

---

## theme_config.json — что править без кода

- `upgrades`, `decor_items`, `office_layout`, `backgrounds`, `rooms`
- `market_stocks`, `achievements`, `ideas`, `projects`
- `xp_icon` — путь к иконке опыта
- `ui_texts`, `style`

После смены спрайтов персонажей: те же имена `pose_0.png`…`pose_3.png` в папке роли.

---

## Типичные баги и где смотреть

| Симптом | Куда |
|---------|------|
| Иконки в углу | `_place_node` / size Control ещё 0 → `call_deferred("_reposition_all")` |
| UI под офисом | CanvasLayer: World=0, UI=10, Modal выше; z_index офиса ≤20 |
| Замок на комнате после покупки | `_refresh_room_tabs` + `upgrades_changed` |
| Кнопки снизу обрезаны | BottomBar = VBox Row1+Row2 |
| Шестерёнка на балансе | gear — **child TopBar**, не absolute top-right |
| Грамоты не двигаются | Admin mode + `achievement_nodes` в drag |

---

## Сейв (поля)

`resource`, `total_earned`, `upgrades`, `decor`, `portfolio`, `market_prices`, `market_history`, `unlocked_achievements`, `founder_xp`, `prestige_count`, `unlocked_skills`, `settings`, `active_projects`, `last_save_time`…

---

## Как просить доработку (шаблон)

1. Приложить **актуальный zip**.
2. Список точечных правок (UI / баланс / контент).
3. При смене фона — таблица координат 0..1 или Admin+JSON.

Не нужно заново присылать полное ТЗ этапов 1–5, если правки локальные: этот `PROJECT.md` + zip достаточны.

### Admin / комнаты (этап UI-баги)
- В редакторе видны **только предметы текущей комнаты** (персонажи + декор комнаты).
- Грамоты только в комнате `management`.
- Декор комнаты в admin показывается весь из `rooms[].decor_items` (без проверки owned).
- Кнопки нижней панели без emoji-стикеров.

### Декор / admin positions (fix)
- Позиции декора читаются и пишутся из `rooms[].decor_items` текущей комнаты.
- `_reposition_all()` больше не берёт координаты из глобального `decor_items` (это сдвигало доску/кактусы после сохранения).
- `set_decor_layout` синхронизирует и room, и global catalog.
- Спавн декора в admin без scale-tween (стабильный drag).

### Важно: каталог декора
- Список товаров всегда из `res://themes/ai_startup/theme_config.json`.
- `user://theme_config.json` хранит только **позиции** (admin), не подменяет ассортимент.
- Если в магазине старые товары — удалите `user://theme_config.json` один раз или просто перезапустите после этого обновления (код больше не подменяет каталог).
- catalog_version=2
