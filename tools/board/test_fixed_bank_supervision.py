import unittest
from fixed_bank_build import health,accepted_groups,JOBS

class WorkerHealthTests(unittest.TestCase):
    def test_shards_cannot_overwrite_other_center_counts(self):
        data={'groups':{'4/A1':3,'4/A2':0,'2/A1':4}}
        self.assertEqual(accepted_groups(data,4,'A1'),{'4/A1':3})
        self.assertEqual(accepted_groups(data,2,''),{'2/A1':4})

    def test_all_eight_groups_have_exactly_one_owner(self):
        owners=[]
        for players,center in JOBS.values():
            owners.extend([(players,center)] if center else [(players,c) for c in ('A1','A2','A3','A9')])
        self.assertEqual(len(owners),8)
        self.assertEqual(len(set(owners)),8)
    def test_previous_run_cannot_cancel_a_new_worker(self):
        self.assertEqual(health(dict(started_unix=1000,budget_ms=180000),999,2500,2400),'initializing')
    def test_long_announced_attempt_is_not_a_hang(self):
        self.assertEqual(health(dict(started_unix=1000,budget_ms=1440000),5,1700),'running')

    def test_cpu_activity_cannot_hide_a_missed_deadline(self):
        self.assertEqual(health(dict(started_unix=1000,budget_ms=180000),0,1301),'deadline_exceeded')

    def test_stale_heartbeat_is_a_warning_before_deadline(self):
        self.assertEqual(health(dict(started_unix=1000,budget_ms=1440000),130,1700),'heartbeat_delayed')

    def test_explicit_worker_failure_is_visible(self):
        self.assertEqual(health(dict(blocked=True),0,1700),'blocked')

if __name__=='__main__':unittest.main()
