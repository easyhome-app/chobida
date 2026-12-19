-- Thêm loại "Chuôi rời". Chạy một lần trong SQL Editor.
alter table public.cues drop constraint if exists cues_kind_check;
alter table public.cues add constraint cues_kind_check check (kind in ('lo', 'carom', 'pha', 'ngon', 'chuoi', 'khac'));
