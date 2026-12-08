import {catalogue,content} from '../../lib/storefront';import Shop,{type Product} from '../shop';
export const dynamic='force-dynamic';export const metadata={title:'Shopping cart | Pratap Tools',robots:{index:false,follow:false}};
export default async function Cart(){const [result,branding]=await Promise.all([catalogue().then(products=>({products,unavailable:false})).catch(()=>({products:[] as Product[],unavailable:true})),content()]);return <Shop products={result.products} unavailable={result.unavailable} content={branding} listing initialCart/>}
