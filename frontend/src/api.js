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
  const data = text ? JSON.parse(text) : {};
  if (!response.ok) throw new Error(data.error || 'Request failed');
  return data;
}
