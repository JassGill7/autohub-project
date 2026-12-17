const API = 'http://localhost:8080/api';

export async function api(path, options = {}) {
  const token = localStorage.getItem('autohub_token');
  const response = await fetch(API + path, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(options.headers || {})
    }
  });
  const text = await response.text();
  let data = {};
  if (text) {
    try {
      data = JSON.parse(text);
    } catch {
      data = { error: text };
    }
  }
  if (response.status === 401 && token && !path.startsWith('/auth/login')) {
    localStorage.removeItem('autohub_token');
    localStorage.removeItem('autohub_user');
    window.dispatchEvent(new CustomEvent('autohub:unauthorized'));
  }
  if (!response.ok) throw new Error(data.error || 'Request failed');
  return data;
}
