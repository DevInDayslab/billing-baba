import { useEffect } from 'react';
import { useLocation } from 'react-router-dom';
import { headTags, routeFor, type HeadTag } from '../seo';

const ATTR = 'data-seo';

function apply(tag: HeadTag) {
  if (tag.tag === 'title') {
    document.title = tag.text;
    return;
  }
  const el = document.createElement(tag.tag);
  for (const [k, v] of Object.entries(tag.attrs)) el.setAttribute(k, v);
  if (tag.tag === 'script') el.textContent = tag.text;
  el.setAttribute(ATTR, '1');
  document.head.appendChild(el);
}

/**
 * Keeps <head> in sync with the SEO route table on every navigation.
 * Static HTML generated at build time already contains the same tags; this
 * replaces them so client-side navigation stays correct too.
 */
export function useSeo() {
  const { pathname } = useLocation();
  useEffect(() => {
    document.head.querySelectorAll(`[${ATTR}]`).forEach((n) => n.remove());
    for (const tag of headTags(routeFor(pathname))) apply(tag);
  }, [pathname]);
}
