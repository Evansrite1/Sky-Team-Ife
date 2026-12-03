"""Builds supabase/RUN-THIS-ONCE.sql: the ONE file that holds every database change
since schema.sql. Run:  python scripts/build-run-once.py
Edit the dated files in supabase/ (or add a new one to PARTS), then rebuild."""
import os, re
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SQL = os.path.join(ROOT, 'supabase')

PARTS = [
    ('2026-11-members.sql', 'Member accounts, office links, Wednesday check-in'),
    ('2026-11-members-2.sql', 'Sponsor name on sign-up'),
    ('2026-11-one-training.sql', 'One training: the Wednesday Senior Manager Training'),
    ('2026-11-directors.sql', 'Directors check in'),
    ('2026-11-zone-members.sql', 'Directors see members in their zone'),
    ('2026-11-extend-today.sql', 'Check-in closing time (6:00pm, or later on an extended day)'),
    ('2026-11-office-managers.sql', 'No approvals; senior managers work inside their office'),
    ('2026-11-manager-signup.sql', 'Senior Manager signs up, picks an office; the office accepts. Security fix'),
    ('2026-11-office-checkin.sql', 'The office login checks in too'),
    ('2026-12-ranks.sql', 'Team Leader rank, change your own status, Director requests need a Director of the zone'),
    ('2026-12-todos.sql', 'A to-do list for everyone'),
]
N = len(PARTS) + 1          # the reminders part is the last

def rd(p):
    return open(p, encoding='utf-8').read()

def body(name):
    s = rd(os.path.join(SQL, name))
    i = s.rfind('commit;')
    assert i > 0, name
    s = s[:i + len('commit;')] + '\n'
    if name == '2026-11-extend-today.sql':      # never overwrite an extension date set since
        a = "on conflict (key) do update set value = excluded.value;"
        assert s.count(a) == 1
        s = s.replace(a, "on conflict (key) do nothing;")
    return s

header = rd(os.path.join(ROOT, 'scripts', 'run-once-header.sql'))
footer = rd(os.path.join(ROOT, 'scripts', 'run-once-footer.sql'))
out = header
for i, (f, title) in enumerate(PARTS, 1):
    out += '\n-- ##### PART %d of %d: %s (%s) #####\n' % (i, N, title, f) + body(f)
out += '\n' + re.sub(r'PART \d+ of \d+: reminders', 'PART %d of %d: reminders' % (N, N), footer)
out = re.sub(r'PART \d+\b(?! of)', 'PART %d' % N, out) if False else out
open(os.path.join(SQL, 'RUN-THIS-ONCE.sql'), 'w', encoding='utf-8').write(out)
print('written', len(out), 'bytes,', N, 'parts')
