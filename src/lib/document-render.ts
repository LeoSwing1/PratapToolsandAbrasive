import {PDFDocument,StandardFonts} from 'pdf-lib';
// Render exactly the supplied billing data. Never silently replace customer names or addresses.
export async function renderCommercePdf(lines:string[]){
 const pdf=await PDFDocument.create(),font=await pdf.embedFont(StandardFonts.Helvetica);
 const size=11,maxWidth=490;let page=pdf.addPage([595.28,841.89]),y=795;
 function draw(line:string){if(y<48){page=pdf.addPage([595.28,841.89]);y=795;}page.drawText(line,{x:48,y,size,font});y-=17;}
 for(const source of lines){
  // Normalize spacing only; preserve all printable characters supported by the embedded font.
  for(const line of source.replace(/\r\n?/g,'\n').replace(/[\t\u00a0\u202f]/g,' ').split('\n')){
   try{font.encodeText(line);}catch{throw Error('Billing document contains characters unsupported by the configured PDF font. Review the document before sending or printing.');}
   let part='';for(const char of line){if(part&&font.widthOfTextAtSize(part+char,size)>maxWidth){draw(part);part='';}part+=char;}draw(part);
  }
 }
 return Buffer.from(await pdf.save());
}
