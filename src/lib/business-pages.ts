export const pageLabels={about:'About us',contact:'Contact us',faq:'Frequently asked questions',shipping:'Shipping policy',returns:'Returns and refund policy',privacy:'Privacy policy',terms:'Terms and conditions'} as const;
export type PageSlug=keyof typeof pageLabels;
export function isPageSlug(s:string):s is PageSlug{return Object.hasOwn(pageLabels,s)}
