-- ##### PART 10 of 10: reminders #####
-- =====================================================================
-- Wednesday, all before the 2:45pm meeting (Lagos is UTC+1):
--   1:00pm  check-in opens: Directors get the code, Senior Managers a nudge
--   2:00pm  same again
--   2:30pm  last call
-- Monday to Thursday, 10:00am: offices (and their Senior Managers) that
--   have not filed last week's or this week's report are told.
--
-- It needs the pg_cron and pg_net extensions and the CRON_SECRET you saved
-- in Vercel. If the secret below still says PUT-YOUR-CRON-SECRET-HERE, or
-- the extensions cannot be switched on, this part prints a notice and does
-- nothing, and the rest of the file is unaffected. Safe to run twice:
-- a job with the same name is replaced.
-- =====================================================================
do $reminders$
declare
  v_secret constant text := 'PUT-YOUR-CRON-SECRET-HERE';
  v_code   constant text := 'https://sky-team-ife.vercel.app/api/code-push';
  v_report constant text := 'https://sky-team-ife.vercel.app/api/report-push';
  v_job    record;
begin
  if v_secret = 'PUT-YOUR-CRON-SECRET-HERE' then
    raise notice 'Reminders NOT scheduled: put your CRON_SECRET into PART 11 and run the file again.';
    return;
  end if;

  begin create extension if not exists pg_cron; exception when others then
    raise notice 'Could not switch on pg_cron (%). Database -> Extensions -> pg_cron, then run again.', sqlerrm; end;
  begin create extension if not exists pg_net; exception when others then
    raise notice 'Could not switch on pg_net (%). Database -> Extensions -> pg_net, then run again.', sqlerrm; end;
  if to_regnamespace('cron') is null or to_regnamespace('net') is null then
    raise notice 'Reminders NOT scheduled: pg_cron and pg_net are not both on yet.';
    return;
  end if;

  -- The old 3:05pm job came after the meeting had started.
  for v_job in select jobid from cron.job where jobname = 'sti-wed-code-305pm' loop
    perform cron.unschedule(v_job.jobid);
  end loop;

  perform cron.schedule('sti-wed-code-1pm',   '0 12 * * 3', format($c$select net.http_post(url := %L, headers := jsonb_build_object('content-type','application/json','x-cron-secret',%L), body := '{}'::jsonb)$c$, v_code, v_secret));
  perform cron.schedule('sti-wed-code-2pm',   '0 13 * * 3', format($c$select net.http_post(url := %L, headers := jsonb_build_object('content-type','application/json','x-cron-secret',%L), body := '{}'::jsonb)$c$, v_code, v_secret));
  perform cron.schedule('sti-wed-code-230pm', '30 13 * * 3', format($c$select net.http_post(url := %L, headers := jsonb_build_object('content-type','application/json','x-cron-secret',%L), body := '{}'::jsonb)$c$, v_code, v_secret));
  perform cron.schedule('sti-report-reminder', '0 9 * * 1-4', format($c$select net.http_post(url := %L, headers := jsonb_build_object('content-type','application/json','x-cron-secret',%L), body := '{}'::jsonb)$c$, v_report, v_secret));
  raise notice 'Reminders scheduled: 3 on Wednesdays, 1 each Monday to Thursday.';
exception when others then
  raise notice 'Reminders NOT scheduled: %', sqlerrm;
end $reminders$;

-- ##### SWITCH ON #####
insert into app_settings (key, value) values ('feature_members', 'true')
on conflict (key) do update set value = 'true';

-- ##### CHECK: every row below should say yes #####
select name, 'yes' as present from (
  select routine_name as name from information_schema.routines
   where routine_schema = 'public'
     and routine_name in ('member_join', 'member_check_in', 'director_check_in', 'office_check_in',
                          'request_manager', 'decide_manager', 'office_requests', 'public_offices',
                          'leave_office', 'remove_member', 'checkin_end')
) t order by 1;
