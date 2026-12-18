export function csrfToken(session: string): string {
  const csrf = session.split('; ').find((value: string) => value.startsWith('bili_jct='))?.substring(9);
  if (!csrf) { throw new Error('登录已失效，请重新扫码'); }
  return csrf;
}

export function authenticatedForm(session: string, fields: Record<string, string>, dual: boolean = false): string {
  const csrf = csrfToken(session);
  const body = Object.keys(fields).map((key: string) =>
    encodeURIComponent(key) + '=' + encodeURIComponent(fields[key])).join('&');
  return body + '&csrf=' + encodeURIComponent(csrf) + (dual ? '&csrf_token=' + encodeURIComponent(csrf) : '');
}
