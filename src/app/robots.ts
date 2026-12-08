import type {MetadataRoute} from 'next';
export default function robots():MetadataRoute.Robots{return {rules:{userAgent:'*',allow:'/',disallow:['/admin/','/admin','/api/','/account','/checkout','/cart','/track','/reviews/']},...(process.env.APP_ORIGIN?{sitemap:process.env.APP_ORIGIN.replace(/\/$/,'')+'/sitemap.xml'}:{})};}
