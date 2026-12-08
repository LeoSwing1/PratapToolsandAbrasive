/** @type {import('next').NextConfig} */
const config={async redirects(){return [{source:'/demo/admin/:path*',destination:'/admin',permanent:false},{source:'/demo/:path*',destination:'/',permanent:false}]}};
export default config;
