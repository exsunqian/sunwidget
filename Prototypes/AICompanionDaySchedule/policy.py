"""Pure decision prototype; no clock, I/O, salary data or platform rendering."""
from dataclasses import dataclass
from hashlib import sha256
from datetime import date, timedelta
from typing import Optional, Tuple, FrozenSet

DAY=86400
ALL=frozenset(f"{i:02}" for i in range(1,21))
WORK=(("03",45),("04",27),("05",8),("06",11),("07",9))
LEISURE=(("13",31),("14",25),("16",29),("17",15))
WINDDOWN=(("16",60),("14",40))

@dataclass(frozen=True)
class Settings:
    bedtime:int=23*60+30
    rest_wake:int=8*60+30
    prework_wake_lead:int=30
    slot_minutes:int=30
    recent_slots:int=2
    countdown_minutes:int=30
    prework_event_minutes:int=15
    start_grace_minutes:int=5
    offwork_grace_minutes:int=2
    sleep_entry_grace_seconds:int=60
    def __post_init__(self):
        assert 0<=self.rest_wake<self.bedtime<1440
        assert 0<=self.prework_wake_lead<=180 and 1<=self.slot_minutes<=60
        assert 0<=self.recent_slots<=8 and 1<=self.countdown_minutes<=60
        assert 1<=self.prework_event_minutes<=60 and 1<=self.start_grace_minutes<=30
        assert 1<=self.offwork_grace_minutes<=30 and 4<=self.sleep_entry_grace_seconds<=120

@dataclass(frozen=True)
class Choice:
    phase:str
    action:Optional[str]
    mode:str # ambient, once, continuous, unavailable
    key:Optional[str]
    reason:str
    next_action:Optional[str]=None

@dataclass(frozen=True)
class Span:
    start:int # seconds from authoritative local midnight
    end:int
    choice:Choice

def local_day(day:str) -> date:
    d=date.fromisoformat(day)
    if d.isoformat()!=day: raise ValueError("Expected canonical YYYY-MM-DD")
    return d

def stable_draw(seed:str, key:str, upper:int) -> int:
    """SHA256 stable by component seed, day, phase and 30-minute slot."""
    return int.from_bytes(sha256((seed+"|"+key).encode("utf-8")).digest()[:8],"big")%upper

def _validate(shifts):
    if shifts is None: return None # unknown: never infer a workday
    ss=tuple(shifts)
    if len(ss)>8 or any(type(a) is not int or type(b) is not int or not 0<=a<b<=1440 for a,b in ss):
        raise ValueError("Invalid shift")
    if any(a[1]>b[0] for a,b in zip(ss,ss[1:])): raise ValueError("Unsorted or overlapping shifts")
    return ss

class Policy:
    """Input is one validated WorkReadout cache row, not a copied holiday engine.
    None = missing/untrusted row, () = explicitly resting. Includes overtime.
    Availability is exact role's imported, approved actions, not other role art.
    Consumer persists event/slot keys ONLY after actual playback starts.
    """
    def __init__(self, day:str, shifts, seed="default", available:FrozenSet[str]=ALL, settings=Settings()):
        self.day=local_day(day); self.shifts=_validate(shifts); self.seed=seed
        self.available=frozenset(available)&ALL; self.s=settings
        first=self.shifts[0][0] if self.shifts else None
        self.wake=min(settings.rest_wake,max(0,first-settings.prework_wake_lead)) if first is not None else settings.rest_wake
        self.spans=self._build()

    def _phase(self,m):
        ss=self.shifts
        if ss is None: return "unknown",()
        if ss:
            active=next(((a,b) for a,b in ss if a<=m<b),None)
            if active:
                if m>=max(ss[-1][0],ss[-1][1]-self.s.countdown_minutes):
                    return "countdown",(("11",100),) if "11" in self.available else WORK
                return "work",WORK
            if ss[0][0]<=m<ss[-1][1]:
                # Lunch only in a real duty gap that overlaps the midday window,
                # not an evening gap before a scheduled overtime block.
                prior=max(b for a,b in ss if b<=m)
                following=min(a for a,b in ss if a>m)
                lunch=max(prior,11*60)
                if lunch<min(following,14*60+30) and lunch<=m<min(following,14*60+30):
                    meal_end=min(following,lunch+30)
                    if m<meal_end: return "lunch",(("08",100),) if "08" in self.available else (("16",100),)
                    if following-lunch>=45:return "nap",(("09",100),) if "09" in self.available else (("16",100),)
                    return "break",(("16",55),("06",45))
                return "awaitingWork", (("06",35),("07",30),("04",35))
        # No more duties today, or known day off / before first shift.
        if ss and max(0,ss[0][0]-self.s.prework_wake_lead)<=m<ss[0][0]:
            return "prework",(("02",100),) if "02" in self.available else (("16",100),)
        if m<self.wake or m>=self.s.bedtime:
            return "sleep",(("20",100),)
        if ss and m<ss[0][0]:return "beforeWorkFree",(("16",60),("06",40))
        if not ss and 11*60+30<=m<12*60+15:return "lunch",(("08",100),) if "08" in self.available else (("16",100),)
        if not ss and 12*60+15<=m<13*60+30:return "nap",(("09",100),) if "09" in self.available else (("16",100),)
        if not ss and m<self.wake+45:return "morning",(("02",100),) if "02" in self.available else (("16",100),)
        dinner_start=max(17*60+30,ss[-1][1] if ss else 0)
        dinner_end=min(self.s.bedtime-60,max(19*60+30,dinner_start+30))
        if dinner_start<=m<dinner_end:return "dinner",(("15",65),("13",15),("14",10),("16",10))
        if self.s.bedtime-60<=m<self.s.bedtime:return "winddown",WINDDOWN
        return "afterwork" if ss else "dayoff",self._leisure(m)

    def _leisure(self,m):
        if 17*60+30<=m<19*60+30:return (("15",65),("13",15),("14",10),("16",10))
        return LEISURE

    def _sleep_key(self,start):
        # One sleep episode spans midnight. Early morning uses prior local
        # date key; 19 cannot be requested merely because a new date begins.
        d=self.day-timedelta(days=1) if start<self.wake*60 else self.day
        return f"{d.isoformat()}:sleep"

    def _build(self):
        # Evaluate the fixed local day, split by semantic changes AND a fixed
        # slot grid. No per-refresh randomness; no huge per-minute playback.
        slots=[]; recent=[]; start=0; work_seen=set(); leisure_seen=set(); dinner_seen=False; work_slots=0; phone_slots=0
        while start<1440:
            phase,pool=self._phase(start)
            end=min(1440,((start//self.s.slot_minutes)+1)*self.s.slot_minutes)
            boundary=next((i for i in range(start+1,end) if self._phase(i)!=(phase,pool)),end)
            end=boundary
            good=tuple((a,w) for a,w in pool if a in self.available)
            # Cooldown is soft: never hide a semantically valid lone asset.
            if phase=="work" or (phase=="countdown" and "11" not in self.available):
                if not ({"03","04"} & self.available):good=tuple((a,w) for a,w in good if a!="05")
            candidates=tuple((a,w) for a,w in good if a not in recent) or good
            if any(a=="05" for a,w in candidates):
                nonphone=tuple((a,w) for a,w in candidates if a!="05") or tuple((a,w) for a,w in good if a!="05")
                cap=sum(w for a,w in nonphone)//3
                candidates=nonphone+((("05",min(8,cap)),) if cap else ())
            # First contextual tour makes all relevant authored actions
            # reachable on a sufficiently long day. Then ordinary weighted
            # rotation resumes. Reserve the first phone visit only after
            # four non-phone work slots, bounding phone to <=1/4 cumulatively.
            if phase=="work":
                if work_slots<3 or (phone_slots+1)*4>work_slots+1:
                    candidates=tuple((a,w) for a,w in candidates if a!="05")
                fresh=tuple((a,w) for a,w in candidates if a not in work_seen and a!="05")
                if fresh:candidates=fresh
                elif ("05" not in work_seen and work_slots>=4 and
                      (phone_slots+1)*4<=work_slots+1 and any(a=="05" for a,w in good)):
                    candidates=(("05",1),)
                else:
                    fresh=tuple((a,w) for a,w in candidates if a not in work_seen)
                    if fresh:candidates=fresh
            if phase in ("afterwork","dayoff"):
                fresh=tuple((a,w) for a,w in candidates if a not in leisure_seen)
                if fresh:candidates=fresh
            if phase=="dinner" and not dinner_seen and "15" in self.available:
                candidates=(("15",1),)
            if not candidates: c=Choice(phase,None,"unavailable",None,"missing exact action or unknown schedule")
            elif phase=="sleep":
                c=Choice(phase,"20","continuous",self._sleep_key(start*60),"sleep without entry replay")
            else:
                key=f"{self.day.isoformat()}:slot:{start:04}:{phase}"
                draw=stable_draw(self.seed,key,sum(w for _,w in candidates))
                action=None
                for a,w in candidates:
                    if draw<w: action=a; break
                    draw-=w
                c=Choice(phase,action,"ambient",key,"weighted contextual choice / first coverage tour")
                if phase=="work":
                    work_seen.add(action);work_slots+=1;phone_slots+=int(action=="05")
                if phase in ("afterwork","dayoff","dinner") and action in {"13","14","16","17"}:leisure_seen.add(action)
                if phase=="dinner" and action=="15":dinner_seen=True
                if self.s.recent_slots:
                    recent=(recent+[action])[-self.s.recent_slots:]
            # Consolidate contiguous sleep spans into one interval, preserving
            # sleep episode ID; unknown phase can be similarly consolidated.
            if slots and slots[-1].choice==c:
                slots[-1]=Span(slots[-1].start,end*60,c)
            else:slots.append(Span(start*60,end*60,c))
            start=end
        return tuple(slots)

    def baseline(self,second:int)->Span:
        if type(second) is not int or not 0<=second<DAY:raise ValueError("Expected second in local day")
        return next(s for s in self.spans if s.start<=second<s.end)

    def choose(self,second:int,*,consumed:FrozenSet[str]=frozenset(),
               salary_event:Optional[str]=None,actual_accrual:bool=False,
               observed_sleep_boundary:bool=False,domain:str="life")->Choice:
        span=self.baseline(second); base=span.choice
        day=self.day.isoformat(); ss=self.shifts
        if domain=="salary":return self.salary_choice(second,salary_event,actual_accrual,consumed)
        if domain=="countdown":return self.countdown_choice(second)
        if domain!="life":raise ValueError("Unknown motion component domain")
        if ss is None:return base
        if ss:
            first,last=ss[0][0]*60,ss[-1][1]*60
            key=f"{day}:start:{first}"
            if ("01" in self.available and key not in consumed and
                base.phase!="countdown" and base.phase!="sleep" and
                max(0,first-self.s.prework_event_minutes*60)<=second<first+self.s.start_grace_minutes*60):
                return Choice("prework","01","once",key,"prepare desk once")
            key=f"{day}:offwork:{last}"
            if (base.phase!="sleep" and "12" in self.available and key not in consumed and
                last<=second<min(DAY,last+self.s.offwork_grace_minutes*60)):
                return Choice("afterwork","12","once",key,"celebrate final duty end once")
        # One yawn near bedtime only while genuinely off duty. No repeated
        # yawn loop or restart catch-up after sleep begins.
        key=f"{day}:yawn"
        if (base.phase=="winddown" and "18" in self.available and key not in consumed
            and (self.s.bedtime-5)*60<=second<self.s.bedtime*60):
            return Choice("winddown","18","once",key,"one bedtime yawn")
        # Trigger 19 only at a LIVE crossing of the actual sleep boundary.
        # On cold start, timeline reload, or at 02:00, show 20 directly.
        # 19 is never used if its required exact continuation 20 is absent.
        if (base.action=="20" and "19" in self.available and observed_sleep_boundary
            and span.start>0 and second-span.start<self.s.sleep_entry_grace_seconds):
            key=base.key+":entry"
            if key not in consumed:
                return Choice("sleep","19","once",key,"natural sleep entry",next_action="20")
        return base

    def salary_choice(self,second:int,event:Optional[str],actual_accrual:bool,
                      consumed:FrozenSet[str]=frozenset())->Choice:
        """Separate salary component: no invented receipt, even in final 30m."""
        base=self.baseline(second).choice
        active=bool(self.shifts and any(a*60<=second<b*60 for a,b in self.shifts))
        key=f"{self.day.isoformat()}:salary:{event}"
        if active and actual_accrual and event and key not in consumed and "10" in self.available:
            return Choice("salary","10","once",key,"explicit actual accrual event")
        return Choice("salary",None,"unavailable",None,"no actual accrual event or exact asset")

    def countdown_choice(self,second:int)->Choice:
        """Separate countdown component: 11 only in final actual work interval."""
        base=self.baseline(second).choice
        if base.phase=="countdown" and "11" in self.available:
            return base
        return Choice("countdown",None,"unavailable",None,"outside countdown animation interval")

    def next_boundary(self,second:int)->int:
        """Advisory timeline planner, not guaranteed WidgetKit cadence.
        Event window boundaries are additive to semantic slot boundaries.
        """
        b=self.baseline(second).end
        if self.shifts:
            first,last=self.shifts[0][0]*60,self.shifts[-1][1]*60
            candidates=[max(0,first-self.s.prework_event_minutes*60),first,
                        first+self.s.start_grace_minutes*60,last,
                        min(DAY,last+self.s.offwork_grace_minutes*60)]
            b=min([b]+[x for x in candidates if second<x<=DAY])
        yawn=(self.s.bedtime-5)*60
        if second<yawn<b:b=yawn
        return b
