alter table public.daily_logs
  add column if not exists vegetables_done boolean not null default false,
  add column if not exists vegetables_photo text,
  add column if not exists fibre_done boolean not null default false;

-- Optional: if you want to mark existing challenge days as completed for the new
-- tasks so old penalty totals do not change, uncomment and run this once.
--
-- update public.daily_logs
-- set vegetables_done = true,
--     fibre_done = true
-- where log_date < current_date;
