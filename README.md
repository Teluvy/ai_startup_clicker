# AI Startup Simulator

## Изменения этой версии

- **Нет центральной кнопки** — клик/тап в любом месте экрана даёт код
- **4 позы персонажей** — цикл `pose_0…pose_3` (см. `sprites/characters/`)
- **Раскладка офиса** — персонажи в нижней зоне «столов», декор по краям, меньше перекрытия фона
- Подсказка «Тапни в любом месте» гаснет через несколько секунд

## Замена спрайтов

Положи свои файлы вместо заглушек:

```
themes/ai_startup/sprites/characters/junior/pose_0.png
…/pose_1.png
…/pose_2.png
…/pose_3.png
```

То же для middle, senior, devops, qa, pm, teamlead, cto, ai.

Иконки в магазине по-прежнему берутся из `sprites/junior.png` и т.д.

## Godot 4.2+

Открыть `project.godot` → F5.
