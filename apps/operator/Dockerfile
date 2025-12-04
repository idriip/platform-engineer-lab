FROM python:3.11-alpine

WORKDIR /operator
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY operator.py .

CMD ["kopf", "run", "--standalone", "operator.py"]
