import {databaseConfigured} from '../lib/db';
import {content,catalogue,emptyContent} from '../lib/storefront';
import {merchandising} from '../lib/merchandising';
import Splash from './splash';
import Shop, {type Product} from './shop';
export const dynamic='force-dynamic';
export default async function Home(){if(!databaseConfigured())return <Shop content={emptyContent} products={[]} unavailable={true}/>;const [result,branding]=await Promise.all([catalogue().then(products=>({products,unavailable:false})).catch(()=>({products:[] as Product[],unavailable:true})),content()]);const {products,unavailable}=result;const merch=await merchandising(products);return <><Splash logo={branding.logo_url||"/branding/pratap-logo.jpg"}/><Shop content={branding} products={products} unavailable={unavailable} merch={merch}/></>}
