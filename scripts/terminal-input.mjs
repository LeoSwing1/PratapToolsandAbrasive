import {createInterface} from 'node:readline/promises';
import {stdin,stdout} from 'node:process';
import {existsSync,readFileSync,writeFileSync} from 'node:fs';
export async function ask(label,{secret=false}={}){
 if(!stdin.isTTY)throw Error('Interactive terminal required for missing setup values. Configure .env.local privately.');
 if(!secret){const rl=createInterface({input:stdin,output:stdout});try{return (await rl.question(label+' ')).trim();}finally{rl.close();}}
 stdout.write(label+' ');return new Promise((resolve,reject)=>{let value='';const wasRaw=stdin.isRaw;const encoding=stdin.readableEncoding;stdin.setRawMode(true);stdin.setEncoding('utf8');stdin.resume();function finish(error){stdin.removeListener('data',onData);stdin.setRawMode(!!wasRaw);stdin.pause();stdin.setEncoding(encoding??'utf8');stdout.write('\n');if(error)reject(error);else resolve(value);}
 function onData(chunk){for(const char of chunk){if(char==='\u0003'){finish(Error('Cancelled'));return;}if(char==='\r'||char==='\n'){finish();return;}if(char==='\u007f'||char==='\b'){value=value.slice(0,-1);continue;}if(char>=' '&&value.length<8192)value+=char;}}stdin.on('data',onData);});
}
export function saveMissingEnv(path,key,value){
 if(!/^[A-Z][A-Z0-9_]*$/.test(key)||typeof value!=='string'||!value||/[\r\n\x00]/.test(value))throw Error('Invalid environment value');
 if(value.includes('"')||value.includes('\\')||value.includes('$')||value.includes('`'))throw Error('Enter this value directly in the private environment file using valid dotenv escaping');
 const existing=existsSync(path)?readFileSync(path,'utf8'):'';const pattern=new RegExp('^'+key+'[ \\t]*=[^\\r\\n]*$','gm');const rows=existing.match(pattern)||[];
 if(rows.length>1)throw Error('Duplicate environment entry: '+key);if(rows.length&&!new RegExp('^'+key+'[ \\t]*=[ \\t]*(?:""|\'\')?[ \\t]*$').test(rows[0]))throw Error('Refusing to overwrite existing '+key);
 const line=key+'="'+value+'"';writeFileSync(path,rows.length?existing.replace(pattern,()=>line):existing+(existing&&!existing.endsWith('\n')?'\n':'')+line+'\n',{mode:0o600});
}
