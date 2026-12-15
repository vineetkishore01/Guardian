import React from 'react';
import ReactDOM from 'react-dom/client';
import App from './App';
import { UnlockControlsProvider } from './components/pairing/UnlockControls';
import './index.css';

ReactDOM.createRoot(document.getElementById('root')!).render(
  <React.StrictMode>
    <UnlockControlsProvider>
      <App />
    </UnlockControlsProvider>
  </React.StrictMode>
);
