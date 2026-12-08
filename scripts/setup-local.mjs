import {readFileSync,writeFileSync,existsSync} from 'node:fs';
import {randomBytes} from 'node:crypto';
if(existsSync('.env.local')){console.log('Existing .env.local preserved. Edit missing variables privately; no changes made.');process.exit(0);}
const initial=readFileSync('.env.example','utf8').replace(/^NEXT_PUBLIC_SUPABASE_URL=$/m,'NEXT_PUBLIC_SUPABASE_URL=https://spuyzftjfraxupetkmzj.supabase.co').replace(/^CRON_SECRET=$/m,'CRON_SECRET='+randomBytes(32).toString('hex')).replace(/^PRINT_AGENT_TOKEN=$/m,'PRINT_AGENT_TOKEN='+randomBytes(32).toString('hex'));
writeFileSync('.env.local',initial,{flag:'wx',mode:0o600});console.log('Created .env.local with project URL and locally generated worker/print secrets. Enter Supabase keys and approved provider credentials privately. Integrations remain disabled.');
