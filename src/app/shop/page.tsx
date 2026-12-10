import {marketplaceData} from '../../lib/marketplace-server';
import {taxonomy} from '../../lib/taxonomy';
import {catalogue,content} from '../../lib/storefront';import Shop,{type Product} from '../shop';
export const dynamic='force-dynamic';export const metadata={title:'Shop tools & abrasives | Pratap Tools'};
export default async function CataloguePage({searchParams}:{searchParams:Promise<{q?:string;category?:string}>}){const params=await searchParams;const [result,branding]=await Promise.all([catalogue().then(products=>({products,unavailable:false})).catch(()=>({products:[] as Product[],unavailable:true})),content()]);const q=typeof params.q==='string'?params.q.slice(0,120):'',category=typeof params.category==='string'?params.category.slice(0,120):'';return <Shop market={await marketplaceData(false)} taxonomy={await taxonomy()} key={q+'|'+category} products={result.products} unavailable={result.unavailable} content={branding} listing initialQuery={q} initialCategory={category}/>}
