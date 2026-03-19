async function api(url, method = 'GET', body) {
  const options = {
    method,
    headers: { 'Content-Type': 'application/json' },
    credentials: 'include'
  };
  if (body) {
    options.body = JSON.stringify(body);
  }

  const response = await fetch(url, options);
  let data = {};
  try {
    data = await response.json();
  } catch (_) {
    data = {};
  }

  if (!response.ok) {
    return { error: data.error || 'Request failed' };
  }
  return data;
}

function showMessage(container, text, isError = false) {
  container.innerHTML = `<div class="message ${isError ? 'error' : ''}">${text}</div>`;
}
