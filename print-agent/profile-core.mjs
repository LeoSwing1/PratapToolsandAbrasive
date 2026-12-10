// No raw printer commands, network addresses or executable names are accepted from the server.
export function validateRoute(route,kind,installed){
 if(!route||route.kind!==kind||!['invoice','label'].includes(kind)||typeof route.profile_id!=='string'||!/^[0-9a-f-]{36}$/i.test(route.profile_id)||typeof route.printer_name!=='string'||!installed.includes(route.printer_name))throw Error('Printer route unavailable');
 const w=route.width_mm,h=route.height_mm,dpi=route.dpi;
 if(typeof w!=='number'||typeof h!=='number'||!Number.isFinite(w)||!Number.isFinite(h)||w<30||w>500||h<30||h>600||!Number.isInteger(dpi)||dpi<72||dpi>1200)throw Error('Invalid printer dimensions');
 if(kind==='invoice'&&(w!==210||h!==297))throw Error('Only authoritative A4 invoice layout is supported');
 if(kind==='label'&&(w<50||w>210||h<50||h>297))throw Error('Invalid label paper');
 return {...route,width_mm:w,height_mm:h};
}
const mm=pt=>pt*25.4/72;
export function assertPageGeometry(pages,route){
 if(!Array.isArray(pages)||!pages.length||pages.length>100||(route.kind==='label'&&pages.length!==1))throw Error('Unsupported page count');
 for(const p of pages){
  if(!p||![p.width,p.height,p.cropWidth,p.cropHeight,p.cropX,p.cropY,p.mediaX,p.mediaY,p.rotation].every(Number.isFinite)||p.rotation%360!==0||Math.abs(p.cropX-p.mediaX)>.25||Math.abs(p.cropY-p.mediaY)>.25||Math.abs(p.cropWidth-p.width)>.25||Math.abs(p.cropHeight-p.height)>.25)throw Error('Unexpected PDF rotation or crop box');
  // Do not stretch or scale provider barcodes. Allow only tiny PDF point rounding.
  if(Math.abs(mm(p.width)-route.width_mm)>.5||Math.abs(mm(p.height)-route.height_mm)>.5)throw Error('Document paper dimensions mismatch; manual inspection required');
 }
}
export async function inspectPdfGeometry(bytes,route){const {PDFDocument}=await import('pdf-lib');const pdf=await PDFDocument.load(bytes);assertPageGeometry(pdf.getPages().map(p=>{const m=p.getMediaBox(),c=p.getCropBox();return {width:m.width,height:m.height,mediaX:m.x,mediaY:m.y,cropWidth:c.width,cropHeight:c.height,cropX:c.x,cropY:c.y,rotation:p.getRotation().angle};}),route);}
export function safePrintSettings(route){if(!route||!Number.isFinite(route.width_mm)||!Number.isFinite(route.height_mm))throw Error('Invalid paper');return '1x,noscale,portrait,simplex,disable-auto-rotation,ignore-pdf-print-settings';}
