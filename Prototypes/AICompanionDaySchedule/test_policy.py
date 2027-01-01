import unittest
from policy import Policy,Settings,ALL,DAY

W=((510,690),(810,1020))
S=((510,690),(840,1050))
def at(h,m=0,s=0):return 3600*h+60*m+s
def act(p,h,m=0,**kwargs):return p.choose(at(h,m),**kwargs)
class ScheduleTests(unittest.TestCase):
    def test_full_days(self):
        for d,shifts in [('2027-01-04',W),('2027-06-08',S),('2027-01-01',()),('2027-01-31',W),('2027-01-04',W+((1080,1140),)),('2028-01-04',None)]:
            p=Policy(d,shifts,'role-A')
            self.assertEqual((p.spans[0].start,p.spans[-1].end),(0,DAY))
            self.assertTrue(all(x.end==y.start for x,y in zip(p.spans,p.spans[1:])))
            self.assertTrue(all(x.start<x.end for x in p.spans))
            for t in range(0,DAY,60):
                x=p.choose(t); self.assertTrue(x.action in ALL or x.action is None)
                self.assertGreater(p.next_boundary(t),t)
    def test_winter_summer_and_prework(self):
        p=Policy('2027-01-04',W)
        self.assertEqual(act(p,7,59).action,'20')
        self.assertEqual(act(p,8,0).phase,'prework')
        self.assertEqual(act(p,8,15).action,'01')
        self.assertEqual(act(p,11,30).phase,'lunch')
        self.assertEqual(act(p,12,0).phase,'nap')
        self.assertEqual(act(p,13,29).phase,'nap')
        self.assertEqual(act(p,13,30).phase,'work')
        self.assertEqual(act(p,16,29).phase,'work')
        self.assertEqual(act(p,16,30).action,'11')
        self.assertEqual(act(p,17,0).action,'12')
        p=Policy('2027-06-08',S)
        self.assertEqual(act(p,13,59).phase,'nap')
        self.assertEqual(act(p,14).phase,'work')
        self.assertEqual(act(p,16,59).phase,'work')
        self.assertEqual(act(p,17).action,'11')
        self.assertEqual(act(p,17,30).action,'12')
    def test_day_off_makeup_unknown(self):
        p=Policy('2027-01-01',())
        self.assertEqual(act(p,8,29).action,'20')
        self.assertEqual(act(p,8,30).phase,'morning')
        self.assertFalse({'01','03','04','05','07','10','11','12'}&{p.choose(x).action for x in range(0,DAY,60)})
        p=Policy('2027-01-31',W)
        self.assertEqual(act(p,8,30).action,'01') # trusted makeup row
        p=Policy('2028-01-01',None)
        self.assertTrue(all(v.choice.action is None for v in p.spans))
    def test_one_shot(self):
        p=Policy('2027-01-04',W)
        a=act(p,8,25); self.assertEqual(a.action,'01')
        self.assertEqual(a.key,act(p,8,31).key)
        self.assertNotEqual(act(p,8,31,consumed=frozenset({a.key})).action,'01')
        self.assertNotEqual(act(p,8,35).action,'01')
        a=act(p,17)
        self.assertEqual(a.key,act(p,17,1).key)
        self.assertNotEqual(act(p,17,1,consumed=frozenset({a.key})).action,'12')
        self.assertNotEqual(act(p,17,2).action,'12')
    def test_overtime_and_lunch_gaps(self):
        p=Policy('2027-01-04',W+((1080,1200),))
        self.assertNotEqual(act(p,16,30).action,'11')
        self.assertNotIn(act(p,17,0).action,('08','09','12'))
        self.assertEqual(act(p,17,30).phase,'awaitingWork')
        self.assertEqual(act(p,19,29).phase,'work')
        self.assertEqual(act(p,19,30).action,'11')
        self.assertEqual(act(p,20).action,'12')
        p=Policy('2027-01-04',((1380,1435),))
        self.assertEqual(act(p,23,30).action,'11')
        self.assertEqual(act(p,23,55).action,'20')
        self.assertEqual(act(p,23,55,observed_sleep_boundary=True).action,'19')
        p=Policy('2027-01-04',((510,690),(710,1000)))
        self.assertEqual(act(p,11,35).phase,'lunch')
        self.assertNotEqual(act(p,11,49).phase,'nap')
    def test_sleep(self):
        p=Policy('2027-01-04',W)
        self.assertEqual(act(p,2,observed_sleep_boundary=True).action,'20')
        self.assertEqual(act(p,23,30).action,'20') # cold refresh
        x=act(p,23,30,observed_sleep_boundary=True)
        self.assertEqual((x.action,x.next_action),('19','20'))
        self.assertEqual(act(p,23,30,consumed=frozenset({x.key}),observed_sleep_boundary=True).action,'20')
        self.assertEqual(act(p,23,31,observed_sleep_boundary=True).action,'20')
        nextp=Policy('2027-01-05',W)
        self.assertEqual(act(p,23,40).key,act(nextp,2).key)
        self.assertEqual(act(Policy('2027-01-04',W,available=ALL-{'20'}),23,30,observed_sleep_boundary=True).action,None)
    def test_salary(self):
        p=Policy('2027-01-04',W); kwargs=dict(salary_event='explicit-1',actual_accrual=True,domain='salary')
        self.assertNotEqual(act(p,10).action,'10')
        a=act(p,10,**kwargs);self.assertEqual(a.action,'10')
        self.assertEqual(act(p,10,1,**kwargs).key,a.key)
        self.assertNotEqual(act(p,10,2,consumed=frozenset({a.key}),**kwargs).action,'10')
        self.assertNotEqual(act(p,12,**kwargs).action,'10')
        self.assertEqual(act(p,16,40,**kwargs).action,'10')
        self.assertNotEqual(act(p,10,salary_event='x').action,'10')
        self.assertNotEqual(act(p,10,actual_accrual=True).action,'10')
    def test_determinism_and_cooldown(self):
        p=Policy('2027-01-04',W,'same');q=Policy('2027-01-04',W,'same')
        self.assertEqual(p.spans,q.spans)
        self.assertEqual(act(p,9,1),act(q,9,2))
        work=[s.choice.action for s in p.spans if s.choice.phase=='work']
        self.assertGreaterEqual(len(set(work)),4)
        self.assertTrue(all(b.choice.action not in [s.choice.action for s in p.spans[max(0,i-2):i]] for i,b in enumerate(p.spans) if b.choice.phase=="work"))
    def test_missing_asset(self):
        p=Policy('2027-01-04',W,available=frozenset({'03','16'}))
        self.assertEqual(act(p,10).action,'03')
        self.assertEqual(act(p,16,40).action,'03') # work continuation not pretend clock
        self.assertIsNone(act(p,23,30).action)
        self.assertEqual(act(p,17,2).action,'16')
        p=Policy('2027-01-04',W,available=frozenset({'10'}))
        self.assertIsNone(act(p,10).action)
    def test_separate_components(self):
        p=Policy("2027-01-04",W)
        self.assertEqual(p.salary_choice(at(16,40),"receipt",True).action,"10")
        self.assertEqual(p.countdown_choice(at(16,40)).action,"11")
        self.assertIsNone(p.salary_choice(at(16,40),None,True).action)
        self.assertIsNone(p.countdown_choice(at(12)).action)
        self.assertEqual(Policy("2027-01-04",((1080,1140),)).baseline(at(11)).choice.phase,"beforeWorkFree")
    def test_single_yawn_and_phone_only(self):
        p=Policy("2027-01-04",W)
        y=act(p,23,25)
        self.assertEqual(y.action,"18")
        self.assertNotEqual(act(p,23,26,consumed=frozenset({y.key})).action,"18")
        self.assertIsNone(act(Policy("2027-01-04",W,available=frozenset({"05"})),10).action)
        self.assertIsNone(act(p,10,salary_event="test",actual_accrual=True,domain="countdown").action)
        self.assertNotEqual(act(p,10,salary_event="test",actual_accrual=True).action,"10")
    def test_complete_day_coverage(self):
        for day,shifts in [("2027-01-04",W),("2027-06-08",S)]:
            for seed in ["A","B","C","D","E"]:
                p=Policy(day,shifts,seed);consumed=set();seen=set()
                for sec in range(0,DAY,60):
                    c=p.choose(sec,consumed=frozenset(consumed),observed_sleep_boundary=(sec==at(23,30)))
                    if c.action:seen.add(c.action)
                    if c.mode=="once":consumed.add(c.key)
                    if sec==at(10):seen.add(p.salary_choice(sec,"actual-event",True).action)
                    work=[s.choice.action for s in p.spans if s.choice.phase=="work"]
                    self.assertTrue(all(4*w[:i+1].count("05")<=i+1 for i in range(len(w))) if (w:=work) else True)
                self.assertEqual(seen,ALL,(day,seed,ALL-seen))
    def test_input_validation(self):
        with self.assertRaises(ValueError):Policy('2027-01-04',((100,80),))
        with self.assertRaises(ValueError):Policy('2027-01-04',((100,200),(150,300)))
        with self.assertRaises(ValueError):Policy('2027-01-04',W).choose(DAY)
    def test_prework_sleep_configurable(self):
        p=Policy('2027-01-04',W,settings=Settings(prework_wake_lead=0))
        self.assertEqual(act(p,8,29).action,'20')
        self.assertEqual(act(p,8,30).action,'01')

if __name__=='__main__':unittest.main()
