# Briefline

Android-first meeting recorder that captures raw PCM audio, transcribes chunks incrementally, and extracts structured minutes, decisions, and tasks.

## Overview

- **Record**: Capture PCM 16-bit 16 kHz mono WAV chunks with a microphone foreground service.
- **Transcribe**: Stream closed chunks to OpenRouter free STT (`fish-audio/transcribe-2-pro:free`).
- **Extract**: Generate minutes, decisions, and tasks using OpenRouter free LLMs (`z-ai/glm-5.3:free`, fallback `nvidia/nemotron-3-ultra-550b-a55b:free`).
- **Review**: Edit tasks, check off action items, and share summaries as text.
