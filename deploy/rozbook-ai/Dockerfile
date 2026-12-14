FROM python:3.11-slim
RUN pip install --no-cache-dir faster-whisper==1.2.1
ENV HF_HUB_DISABLE_XET=1 OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1
RUN python -c "from faster_whisper import WhisperModel; WhisperModel('small',device='cpu',compute_type='int8',cpu_threads=1,download_root='/model')"
ENV HF_HUB_OFFLINE=1
COPY speech.py /speech.py
USER 65534
CMD ["python","-B","/speech.py"]
