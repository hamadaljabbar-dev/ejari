-- حذف فهرس مكرر: profiles_phone_idx نسخة من الفهرس الفريد profiles_phone_key
-- (نفس العمود phone). الفهرس الفريد يكفي للبحث والتفرد.
DROP INDEX IF EXISTS public.profiles_phone_idx;
