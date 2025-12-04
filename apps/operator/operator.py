import kopf
import kubernetes
import yaml
import os

@kopf.on.create('wwt.io', 'v1', 'platformapps')
def create_fn(spec, name, namespace, **kwargs):
    api = kubernetes.client.AppsV1Api()
    app_image = spec.get('image', 'nginx:alpine')
    replicas = spec.get('replicas', 1)

    deployment = {
        "apiVersion": "apps/v1",
        "kind": "Deployment",
        "metadata": {"name": name, "namespace": namespace},
        "spec": {
            "replicas": replicas,
            "selector": {"matchLabels": {"app": name}},
            "template": {
                "metadata": {"labels": {"app": name}},
                "spec": {
                    "containers": [{
                        "name": name,
                        "image": app_image,
                        "ports": [{"containerPort": 80}]
                    }]
                }
            }
        }
    }

    api.create_namespaced_deployment(namespace=namespace, body=deployment)

    kopf.info(body=deployment, reason="Created", message=f"PlatformApp {name} created")


