# PlatformApp Operator Design

CRD: PlatformApp (wwt.io/v1)

Fields:
- spec.image
- spec.replicas

The operator reacts to create events and provisions a matching Deployment.

Future extensions:
- Service and Ingress creation
- Wiring in platform services (RabbitMQ, MongoDB, etc.)
