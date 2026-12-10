import {readFile,access} from 'node:fs/promises';import {execFile} from 'node:child_process';import {promisify} from 'node:util';import {createHash} from 'node:crypto';import {resolve} from 'node:path';import {submitToPrinter} from './core.mjs';import {validateRoute,inspectPdfGeometry} from './profile-core.mjs';
// Local only; no network, job claim, provider calls or server-supplied command.
if(process.platform!=='win32')throw Error('Run on the commissioned Windows station');
const [file,printer,w,h,kind,confirmation]=process.argv.slice(2);
if(!file||!printer||!['invoice','label'].includes(kind)||confirmation!=='--confirm')throw Error('Usage: test-print.cmd "calibration.pdf" "Exact OS printer name" width_mm height_mm label|invoice --confirm');
const exe=process.env.PT_SUMATRA_EXE;if(!exe)throw Error('Set PT_SUMATRA_EXE privately in .env.station');await access(exe);
const {stdout}=await promisify(execFile)('powershell.exe',['-NoProfile','-NonInteractive','-Command','Get-Printer | Select-Object -ExpandProperty Name | ConvertTo-Json -Compress'],{timeout:10000,windowsHide:true,maxBuffer:65536});const v=JSON.parse(stdout.trim()||'[]'),names=Array.isArray(v)?v:[v];
const route=validateRoute({profile_id:'00000000-0000-4000-8000-000000000001',kind,printer_name:printer,width_mm:Number(w),height_mm:Number(h),dpi:203},kind,names);
const path=resolve(file),bytes=await readFile(path);if(bytes.length>10*1024*1024||bytes.subarray(0,5).toString()!=='%PDF-')throw Error('Invalid PDF');await inspectPdfGeometry(bytes,route);console.log('Calibration SHA-256:',createHash('sha256').update(bytes).digest('hex'));await submitToPrinter(exe,printer,path,route);console.log('Print utility accepted the document. Inspect physical output and measure the ruler before commissioning.');
