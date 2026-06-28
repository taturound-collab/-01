-- ============================================================
-- Blissiam Chat - Supabase Database Schema
-- ============================================================
-- 1. รัน script นี้ใน Supabase SQL Editor
-- 2. ไปที่ Database > Replication เปิด realtime สำหรับ tables: messages, queue, rooms
-- 3. ไปที่ Authentication > Settings เปิด Anonymous Sign-Ins
-- ============================================================

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ============================================================
-- PROFILES (ข้อมูลผู้ใช้แบบนิรนาม)
-- ============================================================
CREATE TABLE IF NOT EXISTS profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    display_name TEXT NOT NULL,
    avatar_color TEXT DEFAULT '#c4956a',
    status TEXT DEFAULT 'offline' CHECK (status IN ('online', 'offline', 'in_chat', 'waiting', 'admin')),
    role_preference TEXT CHECK (role_preference IN ('venter', 'listener', 'any')),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    last_seen TIMESTAMPTZ DEFAULT NOW()
);

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Profiles are viewable by authenticated users" 
    ON profiles FOR SELECT USING (auth.role() = 'authenticated');

CREATE POLICY "Users can update own profile" 
    ON profiles FOR UPDATE USING (auth.uid() = id);

CREATE POLICY "Users can insert own profile" 
    ON profiles FOR INSERT WITH CHECK (auth.uid() = id);

-- ============================================================
-- ROOMS (ห้องแชท)
-- ============================================================
CREATE TABLE IF NOT EXISTS rooms (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    venter_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
    listener_id UUID REFERENCES profiles(id) ON DELETE SET NULL,
    status TEXT DEFAULT 'active' CHECK (status IN ('active', 'closed', 'reported')),
    topic TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    ended_at TIMESTAMPTZ,
    ended_by UUID REFERENCES profiles(id)
);

ALTER TABLE rooms ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Rooms viewable by participants" 
    ON rooms FOR SELECT USING (
        auth.uid() = venter_id OR auth.uid() = listener_id OR 
        EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND status = 'admin')
    );

CREATE POLICY "Users can create rooms" 
    ON rooms FOR INSERT WITH CHECK (auth.uid() = venter_id OR auth.uid() = listener_id);

CREATE POLICY "Participants can update rooms" 
    ON rooms FOR UPDATE USING (auth.uid() = venter_id OR auth.uid() = listener_id);

CREATE POLICY "Admins can update any room"
    ON rooms FOR UPDATE USING (
        EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND status = 'admin')
    );

-- ============================================================
-- MESSAGES (ข้อความในแชท)
-- ============================================================
CREATE TABLE IF NOT EXISTS messages (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    room_id UUID NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES profiles(id),
    content TEXT NOT NULL CHECK (LENGTH(content) > 0 AND LENGTH(content) <= 2000),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    is_system BOOLEAN DEFAULT FALSE
);

ALTER TABLE messages ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Messages viewable by room participants" 
    ON messages FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM rooms 
            WHERE id = room_id AND (venter_id = auth.uid() OR listener_id = auth.uid())
        ) OR EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND status = 'admin')
    );

CREATE POLICY "Users can send messages in their rooms" 
    ON messages FOR INSERT WITH CHECK (
        sender_id = auth.uid() AND EXISTS (
            SELECT 1 FROM rooms 
            WHERE id = room_id AND (venter_id = auth.uid() OR listener_id = auth.uid())
        )
    );

-- ============================================================
-- QUEUE (คิวรอจับคู่)
-- ============================================================
CREATE TABLE IF NOT EXISTS queue (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    role TEXT NOT NULL CHECK (role IN ('venter', 'listener')),
    status TEXT DEFAULT 'waiting' CHECK (status IN ('waiting', 'matched', 'cancelled')),
    matched_room_id UUID REFERENCES rooms(id),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    matched_at TIMESTAMPTZ
);

ALTER TABLE queue ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Queue viewable by admins" 
    ON queue FOR SELECT USING (
        EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND status = 'admin')
    );

CREATE POLICY "Users can manage own queue" 
    ON queue FOR ALL USING (user_id = auth.uid());

-- ============================================================
-- REPORTS (รายงานปัญหา)
-- ============================================================
CREATE TABLE IF NOT EXISTS reports (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    reporter_id UUID REFERENCES profiles(id),
    reported_user_id UUID REFERENCES profiles(id),
    room_id UUID REFERENCES rooms(id),
    reason TEXT NOT NULL,
    details TEXT,
    status TEXT DEFAULT 'pending' CHECK (status IN ('pending', 'resolved', 'dismissed')),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    resolved_at TIMESTAMPTZ,
    resolved_by UUID REFERENCES profiles(id)
);

ALTER TABLE reports ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Reports viewable by admins" 
    ON reports FOR SELECT USING (
        EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND status = 'admin')
    );

CREATE POLICY "Users can create reports" 
    ON reports FOR INSERT WITH CHECK (reporter_id = auth.uid());

CREATE POLICY "Admins can update reports"
    ON reports FOR UPDATE USING (
        EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND status = 'admin')
    );

-- ============================================================
-- ADMIN ACCOUNTS (ใช้ร่วมกับ Supabase Auth)
-- ============================================================
-- หมายเหตุ: สร้าง admin ผ่าน Supabase Auth แล้วเพิ่ม metadata { "role": "admin" }
-- หรือใช้ trigger ด้านล่างนี้:

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.profiles (id, display_name, status)
    VALUES (
        NEW.id, 
        COALESCE(NEW.raw_user_meta_data->>'display_name', 'User-' || substr(NEW.id::text, 1, 6)),
        COALESCE(NEW.raw_user_meta_data->>'role', 'offline')
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ============================================================
-- REALTIME SETUP
-- ============================================================
-- รันใน Supabase Dashboard: Database > Replication > Realtime
-- เปิดใช้งาน realtime สำหรับ tables: messages, queue, rooms

-- หรือรันคำสั่งนี้ (ถ้ามีสิทธิ):
-- BEGIN;
--   DROP PUBLICATION IF EXISTS supabase_realtime;
--   CREATE PUBLICATION supabase_realtime;
-- COMMIT;
-- ALTER PUBLICATION supabase_realtime ADD TABLE messages, queue, rooms;

-- ============================================================
-- MATCHING FUNCTION (จับคู่อัตโนมัติ)
-- ============================================================
CREATE OR REPLACE FUNCTION match_users()
RETURNS TRIGGER AS $$
DECLARE
    matched_user UUID;
    new_room_id UUID;
BEGIN
    IF NEW.role = 'venter' THEN
        SELECT user_id INTO matched_user 
        FROM queue 
        WHERE role = 'listener' AND status = 'waiting' AND user_id != NEW.user_id
        ORDER BY created_at ASC LIMIT 1;
    ELSE
        SELECT user_id INTO matched_user 
        FROM queue 
        WHERE role = 'venter' AND status = 'waiting' AND user_id != NEW.user_id
        ORDER BY created_at ASC LIMIT 1;
    END IF;

    IF matched_user IS NOT NULL THEN
        -- Create room
        INSERT INTO rooms (venter_id, listener_id, status)
        VALUES (
            CASE WHEN NEW.role = 'venter' THEN NEW.user_id ELSE matched_user END,
            CASE WHEN NEW.role = 'listener' THEN NEW.user_id ELSE matched_user END,
            'active'
        )
        RETURNING id INTO new_room_id;

        -- Update queue
        UPDATE queue SET status = 'matched', matched_room_id = new_room_id, matched_at = NOW()
        WHERE user_id = matched_user AND status = 'waiting';

        UPDATE queue SET status = 'matched', matched_room_id = new_room_id, matched_at = NOW()
        WHERE id = NEW.id;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trigger_match_users ON queue;
CREATE TRIGGER trigger_match_users
    AFTER INSERT ON queue
    FOR EACH ROW EXECUTE FUNCTION match_users();

-- ============================================================
-- คำสั่งเพิ่ม Admin คนแรก (รันหลังจากสร้าง account ใน Auth)
-- ============================================================
-- UPDATE profiles SET status = 'admin' WHERE id = 'admin-uuid-here';
