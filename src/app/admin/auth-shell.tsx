'use client';
import {usePathname} from 'next/navigation';
import type {ReactNode} from 'react';
export default function AuthShell({children,navigation}:{children:ReactNode;navigation:ReactNode}){const path=usePathname();if(['/admin/login','/admin/forgot-password','/admin/reset-password'].includes(path)||!navigation)return <div className="admin-guest">{children}</div>;return <div className="admin-shell">{navigation}<div className="admin-work">{children}</div></div>}
