const stateEl = document.getElementById('state');
const envEl = document.getElementById('env');
const apiEl = document.getElementById('api');
const healthEl = document.getElementById('health');
const refreshBtn = document.getElementById('refresh');

async function checkService() {
  refreshBtn.disabled = true;
  stateEl.textContent = 'Checking...';

  try {
    const [healthRes, apiRes] = await Promise.all([
      fetch('/health'),
      fetch('/api/hello')
    ]);

    if (!healthRes.ok || !apiRes.ok) {
      throw new Error(`Health HTTP ${healthRes.status}, API HTTP ${apiRes.status}`);
    }
    const healthData = await healthRes.json();
    const apiData = await apiRes.json();

    healthEl.textContent = JSON.stringify(healthData, null, 2);
    apiEl.textContent = JSON.stringify(apiData, null, 2);
    envEl.textContent = apiData.environment;
    const sameRelease = healthData.revision && healthData.revision === apiData.revision;
    stateEl.textContent = healthData.status === 'ok' && sameRelease ? 'Healthy' : 'Error';
  } catch (error) {
    stateEl.textContent = 'Unavailable';
    apiEl.textContent = error.message;
    healthEl.textContent = error.message;
  } finally {
    refreshBtn.disabled = false;
  }
}

refreshBtn.addEventListener('click', checkService);
checkService();
