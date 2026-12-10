/** Editorial departments based on the supplied business profile; never inventory claims. */
export const departments=[
 {title:'Drills & drivers',query:'drill',description:'Cordless, impact and rotary drilling',image:'/branding/cordless-profile.webp'},
 {title:'Grinding & cutting',query:'grinder',description:'Angle grinders and cutting machinery',image:'/branding/cutting-profile.webp'},
 {title:'Power tools & machinery',query:'power tools',description:'Workshop and professional equipment',image:'/branding/workshop-profile.webp'},
 {title:'Abrasives & accessories',query:'abrasive',description:'Discs, bits and tool accessories',image:null},
 {title:'Spare parts',query:'spare parts',description:'Model-specific replacement parts',image:null},
] as const;
export const profileBrands=['Bosch','Makita','DeWalt','INGCO','Endico','Eibenstock'] as const;
export const business={name:'New Pratap Tool & Abrasive',address:'Shop 12/13, Dayal Market, 161 Hapur Road, Chander Puri, Ghaziabad, Uttar Pradesh 201001',phone:'+919810638157',displayPhone:'+91 98106 38157',instagram:'https://www.instagram.com/new_pratap_tool_and_abrasive/',youtube:'https://www.youtube.com/@new_pratap_tool_and_abrasive',maps:'https://share.google/TC1lb8lkiRrMBtrYe'} as const;
const normalize=(v:string)=>v.toLowerCase().replace(/[^a-z0-9\p{L}\p{N}]+/gu,' ').trim();
const synonyms:Record<string,string[]>={drill:['drill','driver','rotary hammer','demolition hammer'],grinder:['grind','cutting','cut off','cutter','saw'], 'power tools':['power tool','drill','grinder','saw','machine','hammer','driver','sander','router','polisher','weld'],abrasive:['abrasive','disc','wheel','bit','accessor','blade','sandpaper'],'spare parts':['spare','replacement','carbon brush','armature','switch','bearing']};
export function matchesTool(p:{name:string;sku:string;model_number?:string;category:string;subcategory?:string;description?:string;specifications?:{label:string;value:string}[]},query:string){const q=normalize(query);if(!q)return true;const hay=normalize([p.name,p.sku,p.model_number,p.category,p.subcategory,p.description,...(p.specifications??[]).flatMap(s=>[s.label,s.value])].filter(Boolean).join(' '));return synonyms[q]?synonyms[q].some(s=>hay.includes(s)):q.split(' ').every(word=>hay.includes(word));}
export function enquiryText(input:{kind:string;brand:string;model:string;quantity:string;details:string}){return ['Hello New Pratap Tool & Abrasive,','I would like to enquire about: '+input.kind,input.brand.trim()&&'Brand: '+input.brand.trim(),input.model.trim()&&'Model / item: '+input.model.trim(),input.quantity.trim()&&'Quantity: '+input.quantity.trim(),input.details.trim()&&'Requirements: '+input.details.trim()].filter(Boolean).join('\n');}
export function whatsappEnquiry(text:string){return 'https://wa.me/'+business.phone.replace(/\D/g,'')+'?text='+encodeURIComponent(text)}
