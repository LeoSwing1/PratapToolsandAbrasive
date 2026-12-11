import {Reset} from '../../auth/recovery-forms';
export const dynamic='force-dynamic';
export default async function Page({searchParams}:{searchParams:Promise<{notice?:string}>}){return <Reset portal="account" notice={(await searchParams).notice}/>}
