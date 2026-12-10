import {createHash,timingSafeEqual} from 'node:crypto';
export const deviceHash=(token:string)=>createHash('sha256').update(token).digest('hex');
export function sameToken(a:string,b:string){return Buffer.byteLength(a)===Buffer.byteLength(b)&&timingSafeEqual(Buffer.from(a),Buffer.from(b));}
export function authorizeStation(token:string,device:{enabled:boolean;token_hash:string}|null,registeredCount:number,legacyToken:string|undefined){if(token.length<32||token.length>256)return false;if(device)return device.enabled&&sameToken(deviceHash(token),device.token_hash);return registeredCount===0&&!!legacyToken&&legacyToken.length>=32&&sameToken(token,legacyToken);}
