# 🎲 D&D Tabletop Overlay

![Godot Engine](https://img.shields.io/badge/Godot-4.x-478CBF?style=for-the-badge&logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-355570?style=for-the-badge)
![C#](https://img.shields.io/badge/C%23-.NET-239120?style=for-the-badge&logo=csharp&logoColor=white)
![Platform](https://img.shields.io/badge/Platform-Windows-0078D6?style=for-the-badge&logo=windows&logoColor=white)

Десктопный оверлей на **Godot 4 (GDScript + C#)** для проведения партий в **D&D**, **Pathfinder** и других настольных ролевых играх поверх любого окна, VTT или карты.

> **[⬇️ Скачать последнюю версию для Windows](https://github.com/AleZ14987/dnd-tabletop-overlay/releases/latest)**

---

## ✨ Возможности

### 🎲 3D-кубы (d4–d20)
* Полноценный физический бросок в 3D-пространстве со звуками столкновений.
* Процедурная генерация граней с цифрами и настройка внешнего вида (цвет кубов, цвет цифр, металличность, шероховатость).
* Автоматическая раскладка выпавших кубов в аккуратную сетку перед камерой (до 5 в ряду) с затемнением фона.
* Подвесная табличка с разбором формулы (например, `47 + 5`) и итоговым результатом.
* Эффект сгорания (Dissolve-шейдер) при закрытии результатов броска.
<img width="1920" height="1080" alt="image" src="https://github.com/user-attachments/assets/d0d2f954-6b41-4d64-accc-155768d5f018" />
<img width="1920" height="1080" alt="image" src="https://github.com/user-attachments/assets/7b988287-7376-4c9d-9632-2857c71707ed" />


### 🌦️ Динамическая погода и атмосфера
* **Осадки и окружение:** дождь, снегопад, листопад (несколько вариантов листьев), многослойный туман/дым.
* **Поверхности:** намокание карты, лужи с отражениями, круги на воде от капель.
* **Шторм:** электрические искры и удары молний со вспышкой и затухающими следами на земле.
* **Зоны укрытий:** возможность задать области на карте (здания, пещеры, навесы), куда не попадают выбранные погодные эффекты.
<img width="1920" height="1080" alt="image" src="https://github.com/user-attachments/assets/328f6bfa-1fe3-4e0f-913f-eb5b8d6da5b1" />


### 🗺️ Карта и инструменты мастера
* **Туман войны** с настраиваемой границей и мягким краем карты.
* **Отдельная карта мастера** для удобного управления полем боя.
* **Тактические инструменты:** метки и текстовые подписи на карте, линейка, измерение радиуса, визуальная указка и трекер инициативы.
* **Режим оверлея (Windows):** прозрачное окно поверх экрана с поддержкой кликов сквозь интерфейс (*click-through* через C#).
<img width="1919" height="1035" alt="image" src="https://github.com/user-attachments/assets/19233f35-26e3-402b-92c0-a792058434ec" />
<img width="857" height="854" alt="image" src="https://github.com/user-attachments/assets/aa8d3117-08c0-4118-a1e4-4f1b2c31989b" />


---

## 🚀 Установка и запуск

### Готовая сборка (Windows)
1. Перейдите в раздел **[Releases](https://github.com/AleZ14987/dnd-tabletop-overlay/releases/latest)** и скачайте `.zip`-архив.
2. Распакуйте **всё содержимое архива** в отдельную папку (рядом с `.exe` должны лежать `.pck` и папка `data_...`).
3. Запустите `.exe`.

### Запуск из исходников
1. Установите **Godot 4 (.NET / Mono версия)** и **.NET SDK**.
2. Клонируйте репозиторий:
   ```bash
   git clone [https://github.com/AleZ14987/dnd-tabletop-overlay.git](https://github.com/AleZ14987/dnd-tabletop-overlay.git)
