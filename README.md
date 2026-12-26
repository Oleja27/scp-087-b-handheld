# SCP-087-B (Handheld GDScript Port)

Лёгкий порт SCP-087-B на чистом GDScript (Godot 4, рендерер `gl_compatibility`, `640x480`) для Linux ARM64 портативных консолей (Anbernic RG35XX H и аналоги).

## Управление
- Левый стик / WASD — движение
- Правый стик / стрелки — обзор
- L1 / R1 / B (Shift / E / F / Space) — бег
- Start / Esc — меню и настройки (яркость, чувствительность стика, Master / SFX / Ambient)
- Select / R — быстрый рестарт

## Сборка `.pck` и запуск на стоке RG35XX H
1. Собрать пакет:
   `godot --headless --path . --export-pack "Linux" scp087b.pck`
2. Скопировать `port/SCP-087-B.sh` и папку `scp087b/` (`scp087b.pck` + ARM64-бинарник `godot4`) в `Roms/APPS/` на SD-карте.
3. Запустить через `App Center -> APPS -> SCP-087-B`.
