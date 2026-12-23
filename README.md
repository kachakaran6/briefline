# Briefline

Android-first meeting recorder that captures raw PCM audio, transcribes chunks incrementally, and extracts structured minutes, decisions, and tasks.

## Overview

- **Record**: Capture PCM 16-bit 16 kHz mono WAV chunks with a microphone foreground service.
- **Transcribe**: Stream closed chunks to OpenRouter free STT (`fish-audio/transcribe-2-pro:free`).
- **Extract**: Generate minutes, decisions, and tasks using OpenRouter free LLMs (`z-ai/glm-5.3:free`, fallback `nvidia/nemotron-3-ultra-550b-a55b:free`).
- **Review**: Edit tasks, check off action items, and share summaries as text.

## Background Recording & Battery Settings

Briefline runs an Android `microphone` foreground service with a partial wake lock and persistent notification while recording.
On devices with aggressive OEM background killers (e.g. MIUI, ColorOS, OneUI), set Battery usage for Briefline to **Unrestricted** in Android App Info if recordings stop after locking the screen.
