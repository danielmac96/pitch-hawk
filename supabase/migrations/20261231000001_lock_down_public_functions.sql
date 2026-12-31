-- Close the database functions and views that anyone with the public (anon)
-- key could still call through /rest/v1/rpc.
--
-- Why earlier revokes did not stick: Postgres grants EXECUTE on every new
-- function to PUBLIC, and anon and authenticated inherit PUBLIC. Earlier
-- migrations revoked from `anon, authenticated` only (for example
-- 20260923204017, 20260923204034), so PUBLIC kept the grant. Others granted
-- anon on purpose when the site still read the database directly; it now
-- reads everything through the `api` edge function with the service role.
--
-- Checked on the live project (MLB Next Pitch) on 2026-12-31:
--   * Supabase's security advisor listed these 8 SECURITY DEFINER functions as
--     callable without signing in. Three of them change data:
--     clear_aggregate_staging, publish_aggregate, prune_player_game_projections.
--   * Every caller in this repo uses the service role: supabase/functions/api
--     and daily-ingest call svc(), warehouse/publish.py needs SUPABASE_KEY
--     (service role). The site (frontend/, dashboard/) only calls the api
--     function, never /rest/v1. pg_cron runs as postgres. None of them is
--     affected.
--   * refresh_pitcher_rolling_stats / refresh_batter_rolling_stats lost their
--     pinned search_path when 20260923204004 re-created them, and anon can
--     still run them (a full rolling-stats rebuild on demand).
--   * The two coverage views are SECURITY DEFINER views with every privilege
--     granted to anon and authenticated; only the coverage functions read them.
--
-- service_role and postgres keep EXECUTE, so nothing in the pipeline changes.

revoke execute on function public.aggregate_freshness()                         from public, anon, authenticated;
revoke execute on function public.clear_aggregate_staging(text)                 from public, anon, authenticated;
revoke execute on function public.publish_aggregate(text)                       from public, anon, authenticated;
revoke execute on function public.prediction_coverage(date, date)               from public, anon, authenticated;
revoke execute on function public.prediction_coverage_pitch(date, date)         from public, anon, authenticated;
revoke execute on function public.projection_calibration(date, date, text)      from public, anon, authenticated;
revoke execute on function public.projection_reliability(text, date, date, int) from public, anon, authenticated;
revoke execute on function public.prune_player_game_projections(int)            from public, anon, authenticated;
revoke execute on function public.refresh_pitcher_rolling_stats()               from public, anon, authenticated;
revoke execute on function public.refresh_batter_rolling_stats()                from public, anon, authenticated;

grant execute on function public.aggregate_freshness()                         to service_role;
grant execute on function public.clear_aggregate_staging(text)                 to service_role;
grant execute on function public.publish_aggregate(text)                       to service_role;
grant execute on function public.prediction_coverage(date, date)               to service_role;
grant execute on function public.prediction_coverage_pitch(date, date)         to service_role;
grant execute on function public.projection_calibration(date, date, text)      to service_role;
grant execute on function public.projection_reliability(text, date, date, int) to service_role;
grant execute on function public.prune_player_game_projections(int)            to service_role;
grant execute on function public.refresh_pitcher_rolling_stats()               to service_role;
grant execute on function public.refresh_batter_rolling_stats()                to service_role;

alter function public.refresh_pitcher_rolling_stats() set search_path = public, pg_temp;
alter function public.refresh_batter_rolling_stats()  set search_path = public, pg_temp;

-- Views: run with the caller's rights, and no direct access for anon or
-- signed-in users. The SECURITY DEFINER coverage functions above still read
-- them as their owner.
alter view public.pitch_prediction_coverage set (security_invoker = true);
alter view public.prediction_coverage_daily  set (security_invoker = true);
revoke all on public.pitch_prediction_coverage from anon, authenticated;
revoke all on public.prediction_coverage_daily  from anon, authenticated;
