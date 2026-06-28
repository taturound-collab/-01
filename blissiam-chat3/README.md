# Blissiam Chat - เว็บแชทรับฟัง/ระบาย (ไม่ระบุตัวตน)

## 📁 ไฟล์ในโปรเจกต์

| ไฟล์ | หน้าที่ |
|------|---------|
| `index.html` | Landing Page - เลือกบทบาท "อยากระบาย" / "อยากรับฟัง" |
| `queue.html` | หน้ารอจับคู่ - แสดงสถานะรอ + real-time matching |
| `chat.html` | ห้องแชท - ส่ง-รับข้อความ real-time |
| `admin-login.html` | หน้าเข้าสู่ระบบสำหรับแอดมิน |
| `admin.html` | Admin Dashboard - จัดการคิว, ห้องแชท, รายงาน, ผู้ใช้ |
| `supabase-schema.sql` | Schema ฐานข้อมูล + RLS policies + triggers |
| `config.js` | ตั้งค่า Supabase URL และ Anon Key (ใช้ร่วมทุกหน้า) |
| `config.example.js` | ตัวอย่าง config สำหรับคัดลอก |
| `setup-check.html` | ตรวจสอบว่า Supabase ตั้งค่าถูกต้องหรือยัง |

## 🚀 ขั้นตอนการติดตั้ง

### 1. สร้างโปรเจกต์ Supabase
- ไปที่ [supabase.com](https://supabase.com) → New Project
- จด `Project URL` และ `anon public key`

### 2. ตั้งค่า Database
- ไปที่ SQL Editor → New query
- คัดลอกเนื้อหาจาก `supabase-schema.sql` ทั้งหมด → Run

### 3. เปิดใช้งาน Realtime
- Database → Replication → Realtime
- เปิดใช้งานสำหรับ tables: `messages`, `queue`, `rooms`

### 4. เปิด Anonymous Sign-Ins
- Authentication → Settings → Anonymous Sign-Ins → ✅ Enable

### 5. สร้าง Admin Account
- Authentication → Users → Invite user (ใส่อีเมล/รหัสผ่านแอดมิน)
- SQL Editor → รันคำสั่ง:
```sql
UPDATE profiles SET status = 'admin' WHERE id = 'admin-uuid-here';
```
(แทน 'admin-uuid-here' ด้วย UUID ของแอดมินที่สร้าง)

### 6. ตั้งค่าเชื่อมต่อ
แก้ไขไฟล์ `config.js` (คัดลอกจาก `config.example.js` ถ้ายังไม่มี):
```javascript
const SUPABASE_URL = 'https://xxxxx.supabase.co';
const SUPABASE_ANON_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...';
```
ค่านี้ใช้ร่วมกันทุกหน้า — ไม่ต้องแก้ในไฟล์ `.html` แยก

### 7. ตรวจสอบการตั้งค่า
เปิด `setup-check.html` ในเบราว์เซอร์เพื่อตรวจว่า config และ database พร้อมหรือยัง

### 8. Deploy
อัปโหลดไฟล์ทั้งหมดขึ้น hosting เช่น:
- Vercel
- Netlify
- GitHub Pages
- หรือใช้ Supabase Storage

## 🏗️ โครงสร้างระบบ

```
┌─────────────┐     ┌─────────────┐     ┌─────────────┐
│  index.html │────▶│  queue.html │────▶│  chat.html  │
│  (Landing)  │     │  (Matching) │     │  (Chat Room)│
└─────────────┘     └─────────────┘     └─────────────┘
                                              │
                                              ▼
                                       ┌─────────────┐
                                       │  Supabase   │
                                       │  Realtime   │
                                       └─────────────┘
                                              │
                                              ▼
                                       ┌─────────────┐
                                       │  admin.html │
                                       │ (Dashboard) │
                                       └─────────────┘
```

## 📊 Database Schema

### Tables
- **profiles** - ข้อมูลผู้ใช้ (นิรนาม)
- **rooms** - ห้องแชท
- **messages** - ข้อความ
- **queue** - คิวรอจับคู่
- **reports** - รายงานปัญหา

### Triggers
- `handle_new_user()` - สร้าง profile อัตโนมัติเมื่อมี user ใหม่
- `match_users()` - จับคู่อัตโนมัติเมื่อมีคนเข้าคิว

## 🔒 ความปลอดภัย

- **RLS (Row Level Security)** - ผู้ใช้เห็นเฉพาะข้อมูลของตัวเอง
- **Anonymous Auth** - ไม่ต้องใส่ข้อมูลส่วนตัว
- **ชื่อสุ่ม** - ใช้ชื่อธรรมชาติแทนชื่อจริง
- **ไม่เก็บประวัติ** - ข้อความไม่ถูกเก็บหลังจบการสนทนา

## 🛠️ Tech Stack

| ส่วน | เทคโนโลยี |
|------|----------|
| Frontend | React 18 + Tailwind CSS (CDN) |
| Backend | Supabase (PostgreSQL + Realtime) |
| Auth | Supabase Anonymous Auth |
| Realtime | Supabase Realtime (Broadcast + Postgres Changes) |

## 📝 หมายเหตุ

- ใช้ React ผ่าน CDN (Babel standalone) เพื่อง่ายต่อการ deploy โดยไม่ต้อง build
- สำหรับ production แนะนำให้ build เป็น static files หรือใช้ Next.js
- สามารถเพิ่มฟีเจอร์เสียง/วิดีโอได้ในอนาคตด้วย WebRTC
