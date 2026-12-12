# Tienda - Proyecto DevOps (DOY0101)

Proyecto de la asignatura Ingeniería DevOps. Es una tienda simple con dos microservicios, y lo importante es todo lo que automatizamos alrededor: ramas, pipelines, Docker, Kubernetes y monitoreo.

## Microservicios

| Servicio | Tecnología | Puerto | Qué hace |
|---|---|---|---|
| `ms-productos` | Java 21 + Spring Boot | 8081 | Catálogo de productos y stock |
| `ms-pedidos` | Python 3.13 + FastAPI | 8000 | Crea pedidos y descuenta stock llamando a ms-productos |

## Estructura del repositorio

```
ms-productos-java/    código, pruebas y Dockerfile del servicio de productos
ms-pedidos-python/    código, pruebas y Dockerfile del servicio de pedidos
k8s/                  manifiestos de Kubernetes, Istio y autoescalado
eks/                  configuración del cluster en AWS EKS
scripts/              despliegue, pruebas de aceptación, tráfico y CloudWatch
.github/workflows/    pipelines de CI y CD
```

## Estrategia de ramas

Usamos **Git Flow**:

| Rama | Para qué sirve |
|---|---|
| `main` | Lo que está en producción. Solo recibe cambios por pull request. |
| `develop` | Donde se juntan las funcionalidades antes de pasar a `main`. |
| `feature/*` | Una rama por cada funcionalidad nueva. Sale de `develop` y vuelve a `develop`. |
| `hotfix/*` | Arreglos urgentes de algo que ya está en `main`. Sale de `main`, vuelve a `main` y después se lleva a `develop`. |

**¿Por qué Git Flow?** Vimos tres opciones:
- **GitHub Flow**: solo `main` y ramas cortas. Es más simple, pero todo va directo a producción.
- **Trunk-based**: todos trabajan sobre `main` con cambios muy chicos. Sirve para equipos con mucha experiencia y muchas pruebas automáticas.
- **Git Flow**: separa lo que está en desarrollo (`develop`) de lo que está en producción (`main`).

Elegimos Git Flow porque el enunciado pide ramas `feature` y `hotfix`, y porque nos sirve tener `develop` como etapa de prueba antes de llegar a producción.

Ejemplos en el repo: `feature/docker`, `feature/kubernetes-istio`, `feature/cicd`, `feature/escalabilidad-monitoreo`, `feature/documentacion` y `hotfix/trafico-producto-inexistente`.

## Convenciones

**Commits:** usamos el formato `tipo: descripción corta`, y en el cuerpo explicamos el porqué del cambio.

| Tipo | Cuándo se usa |
|---|---|
| `feat` | Funcionalidad nueva |
| `fix` | Corrección de un error |
| `build` | Docker y dependencias |
| `ci` / `cd` | Pipelines |
| `docs` | Documentación |
| `chore` | Configuración y tareas varias |

**Pull requests:**
- Ningún cambio entra a `main` sin pull request.
- El PR necesita la aprobación del otro integrante y que el pipeline de CI pase.
- El título dice qué se hizo, y la descripción explica brevemente el cambio.

## Cómo correrlo en local

Con Docker:

```bash
# pruebas unitarias dentro del contenedor
docker build --target test -t ms-productos:test ms-productos-java && docker run --rm ms-productos:test
docker build --target test -t ms-pedidos:test ms-pedidos-python && docker run --rm ms-pedidos:test

# levantar los dos servicios
docker network create tienda
docker build -t ms-productos ms-productos-java
docker build -t ms-pedidos ms-pedidos-python
docker run -d --name ms-productos --network tienda -p 8081:8081 ms-productos
docker run -d --name ms-pedidos --network tienda -p 8000:8000 -e PRODUCTOS_URL=http://ms-productos:8081 ms-pedidos

# pruebas de aceptación
bash scripts/pruebas-aceptacion.sh http://localhost:8081 http://localhost:8000
```

## Pipelines (GitHub Actions)

### CI - `.github/workflows/ci.yml`
Se ejecuta en cada **push a `develop`** y en cada **pull request a `main`**:

1. **Pruebas unitarias dentro del contenedor** (JUnit + JaCoCo y pytest, con mínimo 80% de cobertura).
2. **Trivy**: escanea la imagen Docker.
3. **SonarCloud**: análisis estático del código. Si no pasa el Quality Gate, falla.
4. **Snyk**: revisa vulnerabilidades en las dependencias.
5. **Gitleaks**: busca contraseñas o tokens subidos por error.

Si algo crítico falla, el PR no se puede mergear a `main`.

### CD - `.github/workflows/cd.yml`
Se ejecuta cuando se hace **merge a `main`**:

1. Vuelve a correr las pruebas y **sube las imágenes a Docker Hub** con el SHA del commit, para saber exactamente qué versión está desplegada.
2. **Pruebas de aceptación**: levanta los dos servicios y prueba el flujo completo (crear pedido, descontar stock, errores 404/409/422).
3. **Despliegue en EKS**: solo corre si alguien lo **aprueba** en el environment `produccion`.
4. Actualiza el dashboard y las alarmas de CloudWatch.

### Dependabot
Cada semana revisa las dependencias de Maven, pip, Docker y Actions, y abre PRs hacia `develop`.

### Secrets necesarios
`DOCKERHUB_TOKEN`, `SONAR_TOKEN`, `SNYK_TOKEN`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` y `AWS_SESSION_TOKEN`. Las credenciales de AWS Academy vencen en cada sesión del lab, así que hay que actualizarlas.

## Kubernetes e Istio

- Cluster **EKS** creado con `eksctl create cluster -f eks/cluster.yaml`.
- Namespace `tienda`, con **Istio** inyectando el sidecar en cada pod.
- El **Gateway** y el **VirtualService** de Istio reciben el tráfico de afuera y lo mandan al servicio que corresponde.
- Cada Deployment tiene readiness/liveness probes y límites de CPU y memoria.
- **Escalabilidad:** `ms-pedidos` tiene un HPA que lo escala de 2 a 4 réplicas cuando la CPU pasa el 70%. `ms-productos` queda con 1 réplica porque guarda el stock en memoria.
- **Seguridad:** las imágenes corren con un usuario sin privilegios, los secretos están en GitHub Secrets y `main` está protegida.

## Monitoreo y logs

- **CloudWatch Container Insights** (addon del cluster) junta las métricas y los logs de los pods.
- `scripts/cloudwatch.sh` crea el dashboard **tienda-dashboard** (CPU, memoria, pods activos, reinicios y últimos logs).
- **Alarmas:** avisan si un servicio se reinicia o se queda sin pods.
- **Istio** entrega métricas del tráfico entre servicios.
- `scripts/trafico.sh` genera tráfico para ver las métricas moverse.

## Uso de IA

_Claude: nos ayudó con el paso a paso detallado, ya que muchas veces nos sentimos perdidos dentro de la realización del Examen Transversal. Y además nos ayudó con las configuraciones de Sonar Cloud, y a poner bonito este README, para que se viera mucho más profesional. Además para revisar el repositorio contra la pauta, para verificar el correcto avance._

## Reflexiones personales

### Bastián Millañir
_Esta evaluación me ayudó mucho a conocer y practicar más de los Pipelines CI/CD que se pueden configurar en Actions. Si bien yo trabajo como desarollador, y veo a diario los Actions que se ejecutan por mis PR, nunca había puesto tan en práctica la realización de archivos yml. En general el ramo me gustó harto, porque aspiro a ser un desarrollador integral DevOps con todo el avance de la IA que hay actualmente. Mis colegas desarrolladores del trabajo ya nadie programa ni se sienta a codificar, por lo que noto y veo es solo orquestación de agentes y de GitHub._

### Sofía Huichulef
_En esta ultima evaluacion aprendi que el codigo pasa por diferentes pruebas y escaneos automaticos como usar sonarCloud para la calidad de este y Snyk que busca las vulnerabilidades en las dependencias y muchas mas herramientas que nos sirven este proceso cada una con una finalidad distinta. Que la mayoria de las cosas se pueden hacer atravez de gitbash y las ramas que creamos pasan a develop que con el push corre el CI y en main al hacer merge corre el CD que son cosas que aprendi en este ramo
