const amqp = require("amqplib");
const process = require("process");

const RABBITMQ_URL = process.env.RABBITMQ_URL || "amqp://guest:guest@rabbitmq:5672";

async function start() {
  console.log("Node.js worker starting...");
  try {
    const conn = await amqp.connect(RABBITMQ_URL);
    const channel = await conn.createChannel();
    const queue = "wwt_jobs";

    await channel.assertQueue(queue, { durable: true });
    console.log("Waiting for messages in queue:", queue);

    channel.consume(queue, msg => {
      if (msg !== null) {
        const content = msg.content.toString();
        console.log("Processing message:", content);
        channel.ack(msg);
      }
    });
  } catch (err) {
    console.error("Worker error:", err);
    process.exit(1);
  }
}

start();
