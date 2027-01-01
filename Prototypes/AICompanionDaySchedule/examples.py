"""Generate minute-by-minute candidate schedule plus grouped readable examples."""
from policy import Policy
import csv,json
from pathlib import Path

HERE=Path(__file__).parent
cases=[("winter","2027-01-04",((510,690),(810,1020))),
       ("summer","2027-06-08",((510,690),(840,1050))),
       ("official_holiday","2027-01-01",()),
       ("makeup_sunday","2027-01-31",((510,690),(810,1020))),
       ("overtime","2027-01-04",((510,690),(810,1020),(1080,1200)))]
names=["","Prepare desk","Morning stretch","Typing","Read documents","Sneak phone","Drink water","Shoulder stretch","Lunch meal","Lunch nap","Collect coin","Watch clock","Celebrate off work","Couch gaming","Watch TV","Dinner","Read","Exercise","Yawn","Fall asleep","Deep sleep"]
def hm(m):return f"{m//60:02}:{m%60:02}"
grouped={}
with (HERE/"examples-minute.csv").open("w",encoding="utf-8-sig",newline="") as f:
    writer=csv.writer(f);writer.writerow(["case","date","time","phase","life_action","life_mode","salary_event","countdown_action","event_key"])
    for label,day,shifts in cases:
        p=Policy(day,shifts,"demo-component");consumed=set();rows=[];seen=set()
        for minute in range(1440):
            second=minute*60
            decision=p.choose(second,consumed=frozenset(consumed),observed_sleep_boundary=(minute==1410))
            if decision.action: seen.add(decision.action)
            if decision.mode=="once":consumed.add(decision.key)
            # Synthetic example event, not real pay or a suggestion of receipt.
            salary=p.salary_choice(second,"fixture-accrual",bool(shifts and minute==600))
            if salary.action: seen.add(salary.action)
            countdown=p.countdown_choice(second)
            if countdown.action:seen.add(countdown.action)
            writer.writerow([label,day,hm(minute),decision.phase,decision.action,decision.mode,salary.action,countdown.action,decision.key])
            k=(decision.phase,decision.action,decision.mode)
            if rows and rows[-1]["choice"]==list(k):rows[-1]["end"]=hm(minute+1)
            else:rows.append(dict(start=hm(minute),end=hm(minute+1),choice=list(k),name=names[int(decision.action)] if decision.action else None,
                                  note="one-shot starts only if observed; 19->20 in 3.33s" if decision.mode=="once" else None))
        grouped[label]=dict(date=day,shifts=shifts,coverage=sorted(seen),intervals=rows,
                            separate_salary_fixture="10:00 action 10 only if actual configured accrual event" if shifts else None)
(HERE/"examples-grouped.json").write_text(json.dumps(grouped,indent=2),encoding="utf8")
for label,value in grouped.items():
    print(label, value["coverage"])
    print(" | ".join(f'{r["start"]}-{r["end"]} {r["choice"][1] or "-"}' for r in value["intervals"]))
