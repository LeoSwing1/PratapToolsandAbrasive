import {readdirSync,readFileSync,writeFileSync} from 'node:fs';
import {MIGRATIONS} from '../src/lib/migration-manifest.ts';
const dir='supabase/migrations';const names=readdirSync(dir).filter(n=>/^\d{3}_.*\.sql$/.test(n)).sort();if(names.length!==MIGRATIONS.length||names.some((n,i)=>n!==MIGRATIONS[i]))throw Error('Migrations do not match the manifest. Run: node scripts/sync-migration-manifest.mjs');
const migrations=names.map(n=>({n,sql:readFileSync(dir+'/'+n,'utf8').replace(/^\s*begin;\s*$/im,'').replace(/^\s*commit;\s*$/im,'')}));
// A fresh install must never modify an existing Pratap Tools installation.
const tables=migrations.flatMap(m=>Array.from(m.sql.matchAll(/\bcreate table\s+(?:public\.)?([a-z_]+)\s*\(/gi),x=>x[1]));
const guard=`do $$ declare t text; begin foreach t in array array[${tables.map(t=>"'"+t+"'").join(',')}] loop if to_regclass('public.'||t) is not null then raise exception 'Pratap Tools table already exists: %. Use incremental migrations instead.',t; end if; end loop; end $$;`;
const text='-- PRATAP TOOLS: FRESH SUPABASE PROJECT ONLY. All migrations in a single transaction.\n-- Run once. No business data, products, admin accounts, approved prices or credentials are invented.\nbegin;\nset local search_path=public;\n'+guard+'\n'+migrations.map(m=>'\n-- ===== '+m.n+' =====\n'+m.sql.trim()+'\n').join('')+'\ncommit;\n';writeFileSync('supabase/FRESH_INSTALL.sql',text);
console.log('Generated fresh installer for '+names.length+' migrations.');
