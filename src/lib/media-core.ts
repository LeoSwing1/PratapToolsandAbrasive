export const maxImageBytes=4*1024*1024;
export function imageExtension(bytes:Uint8Array,mime:string):string|null{
 if(bytes.length<16||bytes.length>maxImageBytes)return null;
 if(mime==='image/jpeg'&&bytes[0]===255&&bytes[1]===216&&bytes[2]===255&&bytes[bytes.length-2]===255&&bytes[bytes.length-1]===217)return 'jpg';
 if(mime==='image/png'&&[137,80,78,71,13,10,26,10].every((v,i)=>bytes[i]===v))return 'png';
 if(mime==='image/webp'&&[82,73,70,70].every((v,i)=>bytes[i]===v)&&[87,69,66,80].every((v,i)=>bytes[i+8]===v))return 'webp';
 return null;
}
