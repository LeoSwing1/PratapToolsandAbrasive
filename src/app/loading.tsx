'use client';
import {usePathname} from 'next/navigation';
import BrandLoader from './brand-loader';

export default function Loading(){
 const home=usePathname()==='/';
 return <main className={home?'pt-home-entrance':'pt-loading'} aria-busy="true" aria-label="Opening page">
  {!home&&<BrandLoader/>}
  {!home&&<div className="pt-skeleton pt-skeleton-hero" aria-hidden="true"/>}
 </main>;
}
