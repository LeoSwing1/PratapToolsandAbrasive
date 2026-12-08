// Pure scheduler policy, shared by the worker and regression tests.
export function schedulerOptions(env={}){
 const interval=Number(env.PT_SCHEDULER_INTERVAL_MS||30000),max=Number(env.PT_SCHEDULER_MAX_IDLE_MS||90000),heartbeat=Number(env.PT_WORKER_HEARTBEAT_MS||300000),level=env.PT_WORKER_LOG_LEVEL||'normal';
 if(!Number.isSafeInteger(interval)||interval<15000||interval>90000||!Number.isSafeInteger(max)||max<interval||max>90000||!Number.isSafeInteger(heartbeat)||heartbeat<60000||heartbeat>3600000||!['normal','verbose','quiet'].includes(level))throw Error('Invalid scheduler settings (interval 15000–90000, max idle <=90000, heartbeat 60000–3600000, log level normal/verbose/quiet)');
 return {interval,max,heartbeat,level};
}
export function validateCycle(value){
 if(value?.status==='busy')return {kind:'busy'};
 const keys=['completed','exceptions','failed','review','idle','disabled','checked','busy','pending','skipped','deferred','total'];
 if(!value||!keys.every(k=>Number.isSafeInteger(value[k])&&value[k]>=0)||!Array.isArray(value.steps)||value.steps.length!==value.total||value.exceptions!==value.failed+value.review||value.total!==value.completed+value.exceptions+value.idle+value.disabled+value.checked+value.busy+value.pending+value.skipped||value.deferred>value.skipped)throw Error('Invalid automation summary');
 return {...value,kind:'cycle'};
}
export function advanceDelay(previous,cycle,options){
 if(cycle.kind==='busy')return options.interval;
 if(cycle.kind==='error')return Math.min(options.max,Math.max(options.interval,previous*2));
 if(cycle.completed||cycle.pending||cycle.deferred||cycle.busy)return options.interval;
 if(cycle.exceptions)return Math.min(options.max,Math.max(options.interval,previous*2));
 return Math.min(options.max,Math.max(options.interval,Math.ceil(previous*1.5)));
}
export function cycleSignature(c){
 if(c.kind!=='cycle')return c.kind+':'+(c.code||'');
 return [c.completed,c.failed,c.review,c.idle,c.disabled,c.checked,c.pending,c.skipped,c.busy,c.steps.map(s=>s.name+':'+s.outcome).sort().join(',')].join('|');
}
export function describeCycle(c,delay){
 if(c.kind==='error')return `Worker request failed (${c.code}); retry in ${delay/1000}s`;
 if(c.kind==='busy')return `Another worker holds the processing lock; next check in ${delay/1000}s`;
 return `Worker: ${c.completed} completed · ${c.idle} idle · ${c.disabled} disabled · ${c.checked} checked · ${c.pending} pending · ${c.failed} failed · ${c.review} review · ${c.skipped} skipped · ${c.busy} busy | next check ${delay/1000}s`;
}
export function shouldLog(c,signature,lastSignature,elapsed,options){
 if(options.level==='verbose')return true;
 if(c.kind==='error'||c.kind==='busy')return signature!==lastSignature||elapsed>=options.heartbeat;
 if(c.completed||c.exceptions&&signature!==lastSignature)return true;
 if(options.level==='quiet')return elapsed>=options.heartbeat;
 return signature!==lastSignature||elapsed>=options.heartbeat;
}
