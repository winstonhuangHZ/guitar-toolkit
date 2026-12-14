// Selected on the frozen reserved fixture and recorded acoustic comparison.
// Keep the implementation unchanged from the scored candidate.
import { createDetector as createSpectrumDetector } from './chord-spectrum-candidate.js';
import { tunerPreferences } from './tuner.js';

export function createDetector(sampleRate) {
  return createSpectrumDetector(sampleRate, tunerPreferences().reference);
}
