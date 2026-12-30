# AUGUST TOWN — Roblox Roleplay & FiveM Combat System

โปรเจกต์ **AUGUST TOWN** ระบบพื้นฐานแนว FiveM บน Roblox (รองรับทั้ง **PC และมือถือ**)

## โครงสร้างโปรเจกต์
- `lobby.project.json` — โปรเจกต์หน้าเลือกเซิร์ฟเวอร์ + ระบบคิว (`Lobby.rbxl`)
- `city.project.json` — โปรเจกต์เมืองสำหรับเซิร์ฟ 1, 2, 3 (`City.rbxl`)
- `src/shared/` — ตั้งค่ารวม (`Config.luau`, `ItemDefs.luau`, `WeaponDefs.luau`, `Net.luau`, `UI.luau`)
- `src/serverShared/` — ทะเบียนเซิร์ฟและระบบจองที่นั่งแบบ Atomic (`CityDirectory.luau`)
- `src/lobby/` — ระบบหน้าเลือกเซิร์ฟ + คิวข้ามเซิร์ฟ (`MemoryStoreService`)
- `src/city/` — ระบบเมือง, ข้อมูลผู้เล่น (`DataStore`), เลือด/เกราะ/สลบ/ชุบ, กระเป๋า 15 ช่อง, ร้านค้า, ระบบตีไม้/ปากฉลาม/สวน/หลบ/รำ/ล็อคเป้า, GUI และปุ่มมือถือ
- `src/city/animations/{R15,R6}/*.rbxmx` — ไฟล์อนิเมชัน Roblox `KeyframeSequence` รองรับทั้งตัวละคร R15 และ R6 (และคัดลอกเข้า `ServerStorage/AnimSaves` อัตโนมัติใน Studio)

## วิธีรันด้วย Rojo
```powershell
# รันหน้า Lobby
rojo serve lobby.project.json

# หรือรันหน้าเมือง (เซิร์ฟ 1/2/3)
rojo serve city.project.json
```
หรือเปิดไฟล์ `Lobby.rbxl` และ `City.rbxl` ใน Roblox Studio ได้ทันที!