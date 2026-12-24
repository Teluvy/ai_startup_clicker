# AI Startup Simulator — Universal Clicker

Idle clicker в стиле **neobrutalism + tech**.

## Что сделано (Этап 2 — визуал)

- ✅ Реальные иконки апгрейдов (не цветные квадраты) — flat/neobrutal стиль с толстым контуром и solid-тенью
- ✅ Расширенный список апгрейдов: keyboard, coffee, junior → middle → senior → devops → QA → PM → teamlead → CTO → AI
- ✅ Группировка магазина по категориям (Инструменты / Команда / Инфра / Менеджмент / ИИ)
- ✅ Neobrutalism UI: жирные чёрные контуры, смещённые solid-тени, яркие акценты (электрик-синий, неон-зелёный, жёлтый, розовый)
- ✅ Juice: пружинящая кнопка клика, всплывающий «+X», пульс счётчика, flash при покупке
- ✅ theme_config.json готов к «живому офису» (office_item, visual_tier, decor_items)

## Запуск

Godot 4.x → Open project → F5

Тема: `themes/ai_startup/theme_config.json`

## Структура

```
scenes/          main, upgrade_item, floating_text
scripts/         game_manager, main, upgrade_item, save, formatter
themes/ai_startup/
  theme_config.json
  sprites/       *.png иконки
```

## Дальше (Этап 2 продолжение)

- Сцена офиса + появление персонажей по office_item
- Смена фонов по visual_tier
- Магазин декора
- Частицы кода при клике
