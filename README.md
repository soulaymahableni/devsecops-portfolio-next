# DevSecOps Portfolio — Next.js + Jenkins

Suite du projet DevSecOps (parties 18 à 24).
Parties 1 à 17 (SSH, Docker, Jenkins, CV, Dockerisation, Vagrant) : https://github.com/soulaymahableni/mini-cv

**Environnement** : VM Ubuntu Server (VMware, IP `192.168.190.141`), Node.js 22, Next.js 16, Jenkins sur le port 8080.

---

## V. Migration du Portfolio vers Next.js

### 18. Création du projet

Installation de Node.js 22 sur la VM, puis création du projet :

```bash
sudo apt update && sudo apt install -y curl ca-certificates
curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -
sudo apt install -y nodejs
node --version && npm --version && npx --version

npx create-next-app@latest devsecops-portfolio-next --js --eslint --no-tailwind --app --no-src-dir --import-alias "@/*" --use-npm
cd devsecops-portfolio-next
npm run dev -- -H 0.0.0.0
```

L'option `-H 0.0.0.0` rend le serveur accessible depuis la machine physique : `http://192.168.190.141:3000`.

Sections conservées : **About, Skills, Projects, Experience, Contact**.

![Application Next.js](docs/screenshots/18-nextjs-app.png)

### 19. Composants réutilisables

```text
devsecops-portfolio-next/
├── app/
│   ├── layout.js              # Header + Footer communs
│   ├── page.js                # Accueil : About, Skills, Projects, Experience, Contact
│   ├── globals.css
│   └── projects/
│       ├── page.js            # /projects
│       └── [slug]/page.js     # /projects/project-name
├── components/
│   ├── Header.js
│   ├── About.js
│   ├── Skills.js
│   ├── Projects.js
│   ├── Experience.js
│   ├── Contact.js
│   └── Footer.js
├── data/
│   ├── projects.js
│   └── skills.js
├── Jenkinsfile
└── next.config.mjs
```

### 20. Données séparées des composants

Les informations sont stockées dans `data/` et importées par les composants, qui génèrent l'affichage avec `.map()`.

`data/projects.js` :

```js
export const projects = [
  {
    slug: "portfolio-docker",
    name: "Portfolio dockerisé",
    summary: "Portfolio servi par Nginx dans un conteneur.",
    description: "Image Docker cv-docker basée sur Nginx, lancée avec docker run puis Docker Compose.",
    tech: ["Docker", "Nginx", "Docker Compose"],
  },
  // ...
];

export function getProject(slug) {
  return projects.find((p) => p.slug === slug);
}
```

`data/skills.js` :

```js
export const skills = [
  { name: "Docker", level: 80, description: "Images, conteneurs, Docker Compose" },
  { name: "Jenkins", level: 70, description: "Pipelines CI/CD déclaratifs" },
  // Git, Kubernetes, Ansible, Terraform, Argo CD, Next.js...
];
```

### 21. Pages dédiées aux projets

| Route | Fichier | Rôle |
|---|---|---|
| `/projects` | `app/projects/page.js` | Liste de tous les projets |
| `/projects/project-name` | `app/projects/[slug]/page.js` | Détail d'un projet (route dynamique) |

Exemples : `http://192.168.190.141:3000/projects` et `http://192.168.190.141:3000/projects/portfolio-nextjs`.

<!-- À AJOUTER : captures des deux pages -->
![Liste des projets](docs/screenshots/21-projects.png)
![Détail d'un projet](docs/screenshots/21-project-detail.png)

---

## VI. Premier pipeline Jenkins

### Préparation de Jenkins

Pour que le pipeline puisse utiliser un agent Docker :

```bash
sudo usermod -aG docker jenkins
sudo systemctl restart jenkins
```

Jenkins est accessible depuis la machine physique sur `http://192.168.190.141:8080`.

![Page d'accueil Jenkins](docs/screenshots/22-jenkins-accueil.png)

Plugins installés (Manage Jenkins → Plugins) : **Docker Pipeline**, **Docker Commons**, **Git server**, **SSH server**.

![Installation des plugins](docs/screenshots/22-jenkins-plugins.png)

### 22. Pipeline : récupération du dépôt GitHub

Création du job : **Nouveau Item** → `devsecops-portfolio-pipeline` → type **Pipeline**.

![Création du job](docs/screenshots/22-jenkins-nouveau-item.png)

Configuration du job : *Pipeline script from SCM* → Git → URL du dépôt GitHub → branche `*/main` → Script Path `Jenkinsfile`.

![Job créé](docs/screenshots/22-pipeline-job.png)

Lancement du build n°1 :

![Build en cours](docs/screenshots/22-pipeline-build-en-cours.png)

Résultat : build n°1 réussi (coche verte).

![Pipeline exécuté avec succès](docs/screenshots/22-pipeline-succes.png)

**Jenkinsfile** :

```groovy
pipeline {
    agent {
        docker {
            image 'node:22-alpine'
            args '-u root:root'
        }
    }

    environment {
        CI = 'true'
        NEXT_TELEMETRY_DISABLED = '1'
    }

    stages {
        stage('Checkout') {
            steps {
                git branch: 'main',
                    url: 'https://github.com/soulaymahableni/devsecops-portfolio-next.git'
            }
        }

        stage('Install dependencies') {
            steps {
                sh 'node --version && npm --version'
                sh 'npm ci || npm install'
            }
        }

        stage('Build') {
            steps {
                sh 'npm run build'
            }
        }
    }

    post {
        success { echo 'Build Next.js réussi.' }
        failure { echo 'Le pipeline a échoué, consultez les logs.' }
    }
}
```

### 23. Installation des dépendances

Stage `Install dependencies` : `npm ci` installe les versions exactes du `package-lock.json` (reproductible) ; `npm install` sert de repli si le fichier de verrouillage est absent.

<!-- À AJOUTER : Console Output du stage -->
### 24. Build automatique

Stage `Build` : `npm run build` compile l'application Next.js (`Compiled successfully` dans les logs).

<!-- À AJOUTER : Console Output du stage -->
---

## Publication sur GitHub (SSH)

```bash
git branch -M main
git add .
git commit -m "Portfolio Next.js avec Jenkinsfile"
git remote add origin git@github.com:soulaymahableni/devsecops-portfolio-next.git
git push -u origin main
```

Dépôt : https://github.com/soulaymahableni/devsecops-portfolio-next

---

## VII. Automatisation avec Ansible

**Architecture** :

| VM | IP | Rôle |
|---|---|---|
| `admin-ansible` | `192.168.190.155` | VM d'administration, Ansible installé |
| `automatisation` | `192.168.190.141` | Serveur Ubuntu géré par Ansible (Docker, Node.js, portfolio) |

Ansible est **sans agent** : il se connecte en SSH au serveur et exécute les tâches à distance.

### 25. Installation d'Ansible

Sur la VM `admin-ansible` :

```bash
sudo apt update
sudo apt install -y ansible
ansible --version
```

![Installation d'Ansible](docs/screenshots/25-ansible-install.png)

![Version d'Ansible](docs/screenshots/25-ansible-version.png)

Connexion SSH sans mot de passe vers le serveur (clé ed25519) :

```bash
ssh-keygen -t ed25519
ssh-copy-id automatisation@192.168.190.141
ssh automatisation@192.168.190.141   # connexion sans mot de passe
```

![Génération de la clé SSH](docs/screenshots/25-ssh-keygen.png)

### 26. Inventory et test de communication

Création du dossier de travail :

```bash
mkdir -p ~/devsecops-portfolio/ansible && cd ~/devsecops-portfolio/ansible
```

![Dossier Ansible](docs/screenshots/26-dossier-ansible.png)

`ansible/inventory.ini` :

```ini
[ubuntu_servers]
server1 ansible_host=192.168.190.141 ansible_user=automatisation

[docker_hosts]
server1

[all:vars]
ansible_python_interpreter=/usr/bin/python3
ansible_become_exe=/usr/bin/sudo.ws
```

![Inventory](docs/screenshots/26-inventory.png)

`ansible/ansible.cfg` (évite de répéter `-i inventory.ini`) :

```ini
[defaults]
inventory = inventory.ini
host_key_checking = False
```

![ansible.cfg](docs/screenshots/26-ansible-cfg.png)

Commande :

```bash
ansible all -m ping
```

![Ping Ansible](docs/screenshots/26-ansible-ping.png)

> **Problème rencontré** : Ubuntu 26.04 utilise `sudo-rs` par défaut, dont l'invite de mot de passe n'est pas reconnue par Ansible (`Timeout waiting for privilege escalation prompt`). Solution : utiliser le sudo classique, toujours présent sous le nom `/usr/bin/sudo.ws`, via `ansible_become_exe`.

### 27. Playbook : installation de paquets

`ansible/install_packages.yml` :

```yaml
---
- name: Installer des paquets de base
  hosts: ubuntu_servers
  become: true
  tasks:
    - name: Installer curl, git et tree
      ansible.builtin.apt:
        name:
          - curl
          - git
          - tree
        state: present
        update_cache: true
```

![Playbook dans nano](docs/screenshots/27-playbook-packages-code.png)

```bash
ansible-playbook install_packages.yml -K
```

![Exécution du playbook](docs/screenshots/27-playbook-packages.png)

Une exécution sur des paquets déjà présents donne `changed=0` : Ansible est **idempotent**, il ne refait pas ce qui est déjà en place.

![Idempotence](docs/screenshots/27-idempotence.png)

### 28. Playbook : installation de Docker

`ansible/install_docker.yml` :

```yaml
---
- name: Installer Docker sur Ubuntu
  hosts: docker_hosts
  become: true

  tasks:
    - name: Installer Docker, Docker Compose et Buildx
      ansible.builtin.apt:
        name:
          - docker.io
          - docker-compose-v2
          - docker-buildx
        state: present
        update_cache: true

    - name: Démarrer Docker et l'activer au démarrage
      ansible.builtin.service:
        name: docker
        state: started
        enabled: true

    - name: Ajouter l'utilisateur au groupe docker
      ansible.builtin.user:
        name: "{{ ansible_user }}"
        groups: docker
        append: true

    - name: Récupérer la version de Docker
      ansible.builtin.command: docker --version
      register: docker_version
      changed_when: false

    - name: Récupérer la version de Docker Compose
      ansible.builtin.command: docker compose version
      register: compose_version
      changed_when: false

    - name: Afficher les versions
      ansible.builtin.debug:
        msg:
          - "{{ docker_version.stdout }}"
          - "{{ compose_version.stdout }}"
```

```bash
ansible-playbook install_docker.yml -K
```

Résultat de `docker --version` :

```
Docker version 29.1.3, build 29.1.3-0ubuntu4.1
Docker Compose version 2.40.3+ds1-0ubuntu1
```

![Playbook Docker](docs/screenshots/28-playbook-docker.png)

Les paquets Docker officiels d'Ubuntu (`docker.io`) sont utilisés pour éviter un conflit avec le `containerd` déjà présent. Le playbook est réutilisable sur toute nouvelle VM : il suffit de l'ajouter au groupe `docker_hosts`.

**Bonus** : `ansible/install_node.yml` installe Node.js 22 (npm est inclus dans le paquet `nodejs` d'Ubuntu 26.04, installer `npm` séparément provoque un conflit).

![Playbook Node.js](docs/screenshots/28-playbook-node.png)

---

## VIII. API Node.js / Express

### 29. Structure de l'API

L'API est indépendante du frontend et se lance seule :

```bash
cd api
npm install
npm run dev
```

```
api/
├── Dockerfile
├── .dockerignore
├── .env.example
├── package.json
├── package-lock.json
└── src/
    ├── server.js          # serveur Express et routes
    └── data/
        └── portfolio.js   # profil, projets, compétences
```

![Structure de l'API](docs/screenshots/29-api-structure.png)

![API démarrée](docs/screenshots/29-api-demarree.png)

### 30. GET /api/health

```bash
curl http://192.168.190.141:4000/api/health
```

```json
{ "status": "ok", "message": "API opérationnelle", "uptime": 512.55, "timestamp": "2026-10-20T11:52:39.385Z" }
```

![Route health](docs/screenshots/30-api-health.png)

![Route health avec curl](docs/screenshots/30-api-health-curl.png)

### 31. GET /api/profile

Retourne le nom, le titre, la présentation et les contacts du portfolio.

### 32. GET /api/projects

Retourne la liste des projets (`slug`, `name`, `summary`, `description`, `tech`). Une route `GET /api/projects/:slug` retourne aussi le détail d'un projet.

### 33. GET /api/skills

> **Problème rencontré** : l'API répondait en local mais pas depuis Windows (`ERR_CONNECTION_TIMED_OUT`). Le pare-feu UFW bloquait les ports. Solution : `sudo ufw allow 4000/tcp` et `sudo ufw allow 3000/tcp`.
>
> ![Règles UFW](docs/screenshots/30-ufw-status.png)

### 34. Projets récupérés depuis l'API

Les composants `About`, `Projects` et `Skills` ne lisent plus directement `data/` : ils appellent l'API côté serveur via `lib/api.js`.

```js
const API_URL = process.env.API_URL || "http://127.0.0.1:4000";

async function fetchFromApi(path, fallback) {
  try {
    const res = await fetch(`${API_URL}${path}`, { cache: "no-store" });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    return { data: await res.json(), source: "api" };
  } catch (err) {
    return { data: fallback, source: "local" };   // repli sur data/
  }
}
```

- Un badge **« Données fournies par l'API Express »** indique la source des données.
- Si l'API est arrêtée, les données locales de `data/` sont affichées (badge rouge) : le site reste disponible.
- Les pages utilisent `export const dynamic = "force-dynamic"` : l'API est appelée à chaque requête et non figée au moment du build. Le build (et donc le pipeline Jenkins) fonctionne même sans API.
- Les projets « Automatisation avec Ansible » et « API Node.js / Express » n'existent que dans l'API : leur présence prouve que les données viennent bien de l'API.

![Projets depuis l'API](docs/screenshots/34-projects-api.png)

### 35. Compétences récupérées depuis l'API

![Compétences depuis l'API](docs/screenshots/35-skills-api.png)

---

## IX. Variables d'environnement et configuration

### 36. API_URL

`.env.local` (non versionné) :

```
API_URL=http://127.0.0.1:4000
```

**Pourquoi ne pas coder l'URL en dur ?** L'adresse de l'API change selon l'environnement : `127.0.0.1:4000` en local, `http://api:4000` dans Docker Compose, un nom de domaine en production. Coder l'URL en dur obligerait à modifier le code et reconstruire l'image à chaque changement. Avec une variable d'environnement, la même image fonctionne partout et la configuration reste séparée du code. L'appel se faisant côté serveur, `API_URL` n'est jamais exposée au navigateur.

> `127.0.0.1` est utilisé plutôt que `localhost`, que Node.js 22 peut résoudre en IPv6 (`::1`).

### 37. .env.example

`.env.example` (versionné, sans secret) :

```
# URL de l'API Express, appelée côté serveur par Next.js
# Local          : http://127.0.0.1:4000
# Docker Compose : http://api:4000
API_URL=http://127.0.0.1:4000
```

`api/.env.example` :

```
PORT=4000
CORS_ORIGIN=http://localhost:3000
```

Le `.gitignore` contient `.env*` puis `!.env.example` : les vrais fichiers `.env` ne sont jamais poussés sur GitHub.

---

## X. Dockerisation frontend + API

### 38. Dockerfile du frontend

`next.config.mjs` contient `output: "standalone"`.

```dockerfile
# 1) Installation des dépendances
FROM node:22-alpine AS deps
WORKDIR /app
COPY package*.json ./
RUN npm ci --fetch-retries=5 --fetch-retry-mintimeout=20000 --fetch-retry-maxtimeout=120000 --fetch-timeout=600000

# 2) Build de l'application
FROM node:22-alpine AS builder
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY . .
ENV NEXT_TELEMETRY_DISABLED=1
RUN npm run build

# 3) Image finale minimale (mode standalone)
FROM node:22-alpine AS runner
WORKDIR /app
ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3000 \
    HOSTNAME=0.0.0.0

RUN addgroup -S nextjs && adduser -S nextjs -G nextjs

COPY --from=builder /app/public ./public
COPY --from=builder --chown=nextjs:nextjs /app/.next/standalone ./
COPY --from=builder --chown=nextjs:nextjs /app/.next/static ./.next/static

USER nextjs
EXPOSE 3000
CMD ["node", "server.js"]
```

- **Build multi-étapes** : l'image finale contient seulement l'application compilée, sans code source ni dépendances de développement (image plus légère, surface d'attaque réduite).
- **Utilisateur non root** `nextjs` (bonne pratique DevSecOps).
- `.dockerignore` exclut `node_modules`, `.git`, `.env*`, `api/`, `ansible/` et `docs/`.
- Les options `--fetch-retries` rendent `npm ci` tolérant à une connexion lente.

### 39. Dockerfile de l'API

`api/Dockerfile` :

```dockerfile
FROM node:22-alpine
WORKDIR /app
ENV NODE_ENV=production

COPY package*.json ./
RUN npm ci --omit=dev

COPY src ./src

USER node
EXPOSE 4000
CMD ["node", "src/server.js"]
```

- `--omit=dev` : seules les dépendances de production sont installées (pas de nodemon).
- `package*.json` est copié avant le code pour profiter du cache Docker.
- Exécution avec l'utilisateur non root `node`.

### 40. Construction des images

```bash
docker build -t devsecops-api ./api
docker build --network=host -t devsecops-portfolio .
docker images | grep devsecops
```

![Images Docker](docs/screenshots/40-docker-images.png)

> **Problème rencontré** : `npm ci` restait bloqué (`ETIMEDOUT`) pendant le build, à cause du réseau de la VM (k3s y est aussi installé). Solution : build avec le réseau de l'hôte (`--network=host`, ou `network: host` dans le Compose).

### 41. Docker Compose

`docker-compose.yml` :

```yaml
services:
  api:
    build:
      context: ./api
      network: host
    image: devsecops-api
    container_name: devsecops-api
    environment:
      - PORT=4000
      - CORS_ORIGIN=http://localhost:3000
    ports:
      - "4000:4000"
    healthcheck:
      test: ["CMD", "wget", "-qO-", "http://127.0.0.1:4000/api/health"]
      interval: 10s
      timeout: 3s
      retries: 5
    networks:
      - portfolio-net
    restart: unless-stopped

  frontend:
    build:
      context: .
      network: host
    image: devsecops-portfolio
    container_name: devsecops-portfolio
    environment:
      - API_URL=http://api:4000
    ports:
      - "3000:3000"
    depends_on:
      api:
        condition: service_healthy
    networks:
      - portfolio-net
    restart: unless-stopped

networks:
  portfolio-net:
    driver: bridge
```

```bash
docker compose up -d
docker compose ps
```

```
NAME                  IMAGE                 SERVICE    STATUS                    PORTS
devsecops-api         devsecops-api         api        Up (healthy)              0.0.0.0:4000->4000/tcp
devsecops-portfolio   devsecops-portfolio   frontend   Up                        0.0.0.0:3000->3000/tcp
```

Le `healthcheck` vérifie `/api/health` ; grâce à `depends_on: condition: service_healthy`, le frontend ne démarre qu'une fois l'API prête.

### 42. Communication frontend ↔ API

Dans Compose, `API_URL=http://api:4000` : **`api` est le nom du service**, résolu par le DNS interne de Docker sur le réseau `portfolio-net`. Le frontend joint l'API sans connaître son adresse IP.

```bash
docker compose exec frontend wget -qO- http://api:4000/api/health
```

```json
{"status":"ok","message":"API opérationnelle","uptime":168.75,"timestamp":"2026-10-20T14:14:33.164Z"}
```

![Frontend vers API par le nom de service](docs/screenshots/42-wget-api.png)

![Portfolio alimenté par l'API](docs/screenshots/42-portfolio-api.png)

Démonstration du repli : `docker compose stop api` → le portfolio affiche les données locales ; `docker compose start api` → les données de l'API reviennent.

---

# Activité 4 : Vagrant/Ansible, sécurisation de l'API, PostgreSQL, tests et pipeline DevSecOps

## Avancement

| Partie | Questions | État |
|---|---|---|
| 11. Vagrant + Ansible | 43-45 | ✅ fait |
| 12. API sécurisée | 46-52 | ✅ fait |
| 13. PostgreSQL / Prisma | 53-56 | ✅ fait |
| 14. Tests | 57-60 | ✅ fait |
| 15. Jenkins tests + images | 61-63 | ✅ fait |
| 16. Pipeline DevSecOps | 64-69 | ✅ fait (Dependency-Check non bloquant, voir Q67) |

---

## 11. Vagrant + Ansible

### Q43 : playbook de déploiement du Portfolio

```bash
cd ~/portfolio-iac
vagrant provision        # lance : ansible-playbook ansible/site.yml
```

Le playbook (`vagrant/ansible/site.yml`) utilise deux rôles : `docker_install` (Docker + plugin Compose) et `portfolio_deploy` (clone du dépôt, `docker compose up -d --build`, attente du port 3000, affichage de `docker ps`).

![Playbook Ansible](docs/captures/q43-ansible-playbook.png)
![Portfolio accessible](docs/captures/q43-portfolio-accessible.png)

### Q44 : lancement automatique d'Ansible par Vagrant

`vagrant up` -> création de la VM -> provisioner `ansible_local` -> installation de Docker -> déploiement du Portfolio.

![Automatisation complète](docs/captures/q44-vagrant-ansible-auto.png)

### Q45 : destroy puis up

```bash
vagrant destroy -f
vagrant up
```
Voir les captures dans la section « Activité 4 : compléments » plus bas.

---

## 12. Évolution et sécurisation de l'API

### Q46 : route `POST /api/contact`

```bash
curl -i -X POST http://localhost:4000/api/contact \
  -H "Content-Type: application/json" \
  -d '{"name":"Soulayma","email":"test@example.com","message":"Bonjour, ceci est un test"}'
```
Réponse : `HTTP/1.1 201 Created` — `{"message":"Message reçu","id":1}`

![201 Created](docs/captures/q46-post-contact-201.png)

### Q47 : formulaire Next.js connecté à l'API

Le formulaire (`components/Contact.jsx`) appelle `app/api/contact/route.js`, qui relaie vers l'API Express (`API_URL`).

![Envoi réussi](docs/captures/q47-formulaire-succes.png)

### Q48 : validation stricte avec Zod

Schéma `.strict()` : champs inconnus, email invalide ou message trop court -> `400`.

![Requête refusée (Zod)](docs/captures/q48-zod-400.png)

### Q49 : gestion centralisée des erreurs

Un seul middleware d'erreur renvoie un JSON propre, sans stack trace (ex. JSON malformé -> 400).

![Erreur centralisée](docs/captures/q49-erreur-json-400.png)

### Q50 : headers de sécurité Helmet

```bash
curl -I http://localhost:4000/api/health
```
![Headers Helmet](docs/captures/q50-helmet-headers.png)

### Q51 : rate limiting (5 requêtes / 15 min sur `POST /api/contact`)

Les 5 premières requêtes passent (201), la 6e est refusée (429).

![Script 201 puis 429](docs/captures/q51-rate-limit-429-script.png)
![Réponse 429](docs/captures/q51-rate-limit-429-detail.png)

### Q52 : OWASP API Security Top 10

| Risque OWASP | Concerne notre API ? | Mesure en place / prévue |
|---|---|---|
| API1 Broken Object Level Authorization | Faible (pas de comptes utilisateurs) | Aucune ressource privée exposée ; à prévoir si authentification ajoutée |
| API2 Broken Authentication | Non (API publique en lecture) | Prévu : authentification pour toute future route d'administration |
| API3 Broken Object Property Level Authorization | Oui | Zod `.strict()` : seuls `name`, `email`, `message` sont acceptés |
| API4 Unrestricted Resource Consumption | Oui | Rate limiting 5/15 min sur `/api/contact` ; corps JSON limité à 10 kb |
| API5 Broken Function Level Authorization | Faible | Seules des routes GET publiques + un POST de contact |
| API6 Unrestricted Access to Sensitive Business Flows | Oui (spam du formulaire) | Rate limiting ; prévu : captcha |
| API7 Server Side Request Forgery | Non | L'API n'appelle aucune URL fournie par l'utilisateur |
| API8 Security Misconfiguration | Oui | Helmet, `x-powered-by` désactivé, CORS restreint (`CORS_ORIGIN`), erreurs sans stack trace, secrets en variables d'environnement |
| API9 Improper Inventory Management | Faible | Routes documentées dans ce README |
| API10 Unsafe Consumption of APIs | Non | Aucune API tierce consommée |

---

## 13. PostgreSQL et Prisma

### Q53 : service PostgreSQL dans Docker Compose

Service `db` : image `postgres:16-alpine`, healthcheck `pg_isready`, volume `pgdata`.

![docker-compose.yml](docs/captures/q53-docker-compose-yml.png)
![docker compose ps](docs/captures/q53-compose-ps-env-example.png)

### Q54 : enregistrement des messages en base

```bash
docker compose exec db psql -U portfolio -d portfolio -c 'SELECT * FROM "Message";'
```
![Données en table](docs/captures/q54-select-message.png)
![Deux lignes](docs/captures/q54-select-message-2lignes.png)

### Q55 : migrations Prisma

```bash
cd api
npx prisma migrate dev --name init     # développement
npx prisma migrate deploy              # production (lancé au démarrage du conteneur API)
```
![Migration](docs/captures/q55-prisma-migrate.png)

### Q56 : variables dans `.env.example`

`POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`, `DATABASE_URL` (valeurs factices uniquement ; le vrai `.env` n'est pas versionné).

![.env.example](docs/captures/q56-env-example.png)

---

## 14. Tests applicatifs

### Q57 : test frontend (Vitest + Testing Library)

```bash
npm test
```
3 tests passés (`tests/Contact.test.jsx`).

![Tests frontend](docs/captures/q57-test-frontend-vitest.png)

### Q58-59 : tests API (Jest + Supertest) : route, entrées invalides, injections, requêtes malformées

```bash
cd api && npm test
```
17 tests passés (`api.test.js`, `security.test.js`).

![Tests API](docs/captures/q58-59-tests-api-jest.png)

### Q60 : test d'intégration frontend -> API -> PostgreSQL

```bash
npm run test:integration     # bash tests/integration.sh
```
![Intégration](docs/captures/q60-test-integration.png)

---

## 15-16. Jenkins et pipeline DevSecOps

Le `Jenkinsfile` enchaîne : Checkout + Git SHA, Tests API, Tests Frontend (conteneur `node:22-alpine`), Gitleaks, Semgrep, npm audit, Dependency-Check, build des images `devsecops-portfolio:<SHA>` et `devsecops-api:<SHA>`, Trivy (échec si CRITICAL).

![Jenkins](docs/captures/q61-jenkins-build.png)

---

# Activité 4 : compléments (Vagrant, Jenkins, pipeline DevSecOps)

## Q44 et Q45 : Vagrant, Ansible et redéploiement automatique

`vagrant up` crée la VM, lance Ansible (`ansible_local`), installe Docker, puis déploie le Portfolio avec Docker Compose. Test de la Q45 : la VM est détruite puis recréée, et le Portfolio est redéployé sans intervention.

```bash
cd ~/portfolio-iac
vagrant destroy -f
vagrant up
```

Résultat : `PLAY RECAP` avec `ok=9 changed=4 failed=0`.

Portfolio accessible après le redéploiement :

## Q61 à Q69 : pipeline Jenkins

Le `Jenkinsfile` exécute : tests de l'API et du frontend, Gitleaks, Semgrep, npm audit, Dependency-Check (non bloquant), build des images `devsecops-portfolio` et `devsecops-api` taguées avec le Git SHA, puis Trivy.

| Question | Outil | Résultat |
|---|---|---|
| Q64 | Gitleaks | Aucun secret détecté |
| Q65 | Semgrep | 0 finding (un faux positif CSRF a été justifié avec `nosemgrep`, car l'API est stateless) |
| Q66 | npm audit | 0 vulnérabilité critique (Next.js mis à jour de 16.4.0 vers 16.4.3) |
| Q67 | Dependency-Check | Configuré et non bloquant : la base NVD exige une clé API, indisponible dans le lab. La détection est assurée par `npm audit` |
| Q68 | Trivy | Aucune vulnérabilité CRITICAL dans les deux images |

Exemple de dépendances vulnérables détectées (Q67) :

### Q69 : pipeline réussi et pipeline échoué

Le pipeline échoue dès qu'un secret ou une vulnérabilité critique est détecté. Sur la capture : le build **#10 est réussi** et le build **#9 a échoué** (Trivy). Le build #6 avait aussi échoué sur Semgrep (faux positif CSRF).

Le détail de chaque scanner est visible dans la console du build Jenkins (job `devsecops-portfolio-pipeline`).

---

# Activité 5 : GitHub Actions et sécurité GitHub (Q70–78)

## Q70 à Q73 : workflow CI

Le workflow `.github/workflows/ci.yml` se déclenche à chaque `push` sur `main` et à chaque Pull Request. Il contient six jobs :

| Job | Rôle | Outil |
|---|---|---|
| `tests-api` | Tests de l'API | Jest, Supertest |
| `tests-frontend` | Tests du frontend | Vitest |
| `secrets` | Détection de secrets | Gitleaks |
| `sast` | Analyse statique du code | Semgrep |
| `dependencies` | Contrôle des dépendances | `npm audit` (seuil critique) |
| `images` | Construction des deux images Docker puis scan | Docker, Trivy (CRITICAL, `--exit-code 1`) |

Le job `images` dépend des deux jobs de tests : si un test échoue, les images ne sont pas construites.

![Workflow GitHub Actions réussi](docs/captures/q70-github-actions-vert.png)

## Q74 : CodeQL et comparaison avec Semgrep

CodeQL est activé par le workflow `.github/workflows/codeql.yml` (push, Pull Request et analyse hebdomadaire). Il a levé une alerte **Permissive CORS configuration** (gravité moyenne) dans `api/src/app.js` : l'API autorisait toutes les origines (`*`). L'alerte a été corrigée en limitant l'origine par défaut (variable `CORS_ORIGIN`), puis fermée.

Avant la correction :

![CodeQL, alerte ouverte](docs/captures/q74-codeql-avant.png)

Après la correction :

![CodeQL, alerte fermée](docs/captures/q74-codeql-apres.png)

| Critère | Semgrep | CodeQL |
|---|---|---|
| Alerte détectée | Absence de protection CSRF (`express-check-csurf-middleware-usage`) | Configuration CORS permissive |
| Pertinence | Faux positif : l'API est stateless, sans cookie ni session | Vraie alerte |
| Traitement | Exception `nosemgrep` avec justification écrite dans le code | Correction du code, alerte fermée |
| Où lire le résultat | Journal du job `sast` | Onglet Security, Code scanning |
| Rôle dans le pipeline | Bloque la CI (`--error`) | Analyse plus profonde du flux de données |

Les deux outils sont complémentaires : Semgrep est rapide et bloque la Pull Request, CodeQL détecte des problèmes que les règles simples de Semgrep ne voient pas.

## Q75 : Dependabot

Le fichier `.github/dependabot.yml` surveille chaque semaine les dépendances npm (`/` et `/api`), les images Docker (`/` et `/api`) et les actions GitHub. Les messages de commit suivent la convention (`chore(deps)`, `chore(docker)`, `ci`). Un **cooldown de 7 jours** a été ajouté pour ne pas proposer une version publiée depuis moins d'une semaine (une version malveillante est souvent retirée dans les premiers jours). Cette règle a été demandée par Semgrep (`dependabot-missing-cooldown`).

![Paramètres de sécurité : graphe de dépendances et alertes Dependabot](docs/captures/q75-parametres-securite-dependabot.png)

![Liste des Pull Requests ouvertes par Dependabot](docs/captures/q75-dependabot-liste-prs.png)

Exemple de Pull Request générée automatiquement :

![Pull Request Dependabot](docs/captures/q75-dependabot-pr.png)

## Q76 : permissions du GITHUB_TOKEN

Le workflow CI et le workflow Release déclarent `permissions: contents: read` (lecture seule) au niveau global. Les jobs qui ont besoin de plus reçoivent uniquement ce qui est nécessaire :

| Workflow | Job | Permissions supplémentaires | Raison |
|---|---|---|---|
| `codeql.yml` | `analyze` | `security-events: write` | Publier les résultats dans l'onglet Security |
| `release.yml` | `release` | `contents: write`, `issues: write`, `pull-requests: write` | Créer le tag et la release |

Principe du moindre privilège : si le token fuit ou si une action tierce est compromise, les dégâts sont limités.

## Q77 : actions épinglées par SHA

Les actions tierces sont référencées par le **SHA du commit**, avec la version en commentaire :

```yaml
- uses: actions/checkout@34e114876b0b11c390a56381ad16ebd13914f8d5 # v4.3.1
- uses: actions/setup-node@49933ea5288caeca8642d1e84afbd3f7d6820020 # v4.4.0
- uses: github/codeql-action/analyze@9b3254085494b55a0f7c4c2b3d2d52cc712ce370 # v4.39.1
```

**Pourquoi la chaîne CI/CD est une surface d'attaque.** Un tag comme `@v4` est modifiable : si le compte d'un mainteneur est compromis, l'attaquant peut déplacer le tag vers du code malveillant, qui s'exécuterait dans notre pipeline avec accès au code, aux secrets et au token. Un SHA est immuable. Plus largement, le pipeline exécute du code tiers, manipule des secrets et produit les artefacts livrés en production : le compromettre revient à compromettre tout ce qu'il livre. Dependabot (écosystème `github-actions`) propose ensuite les mises à jour de ces SHA de façon contrôlée.

## Q78 : GitHub Actions et Jenkins

| Critère | GitHub Actions | Jenkins |
|---|---|---|
| Hébergement | Géré par GitHub | Auto-hébergé (notre VM) |
| Configuration | YAML dans `.github/workflows` | `Jenkinsfile` (Groovy) |
| Maintenance | Aucune | Mises à jour, plugins, disque, mémoire |
| Intégration avec GitHub | Native (checks de PR, CodeQL, Dependabot) | Via plugins |
| Contrôle et coûts | Minutes limitées, runners GitHub | Contrôle total, coût matériel |
| Réseau | Accès Internet rapide | Dépend de la VM (lent ici) |

---

# Activité 6 : Git Workflow (Q79–84)

## Q79 : stratégie Git et nommage des branches

Flux de travail : `branch` → `Pull Request` → `review` → `merge`. Personne ne pousse directement sur `main`. Chaque changement passe par une branche courte, une Pull Request vérifiée par la CI, puis un merge.

Format des branches : `<type>/<description-courte-en-minuscules-avec-tirets>`

| Préfixe | Usage | Exemple |
|---|---|---|
| `feat/` | Nouvelle fonctionnalité | `feat/formulaire-contact` |
| `fix/` | Correction de bug | `fix/validation-email` |
| `docs/` | Documentation | `docs/readme-activite-6` |
| `ci/` | Pipeline, workflows | `ci/dependabot-cooldown`, `ci/semantic-release` |
| `build/` | Dockerfile, build | `build/api-multistage` |
| `chore/` | Maintenance, dépendances | `chore/maj-dependances` |
| `test/` | Tests | `test/echec-volontaire` |

Pull Request avec tous les contrôles verts, prête à être mergée :

![Pull Request verte](docs/captures/q79-pr-verte.png)

Après le merge (branche supprimée) :

![Pull Request mergée](docs/captures/q79-pr-mergee.png)

## Q80 : protection de la branche principale

Un ruleset GitHub `protect-main` est actif sur la branche par défaut :

- Pull Request obligatoire avant le merge (push direct interdit)
- suppression de la branche interdite
- force push interdit
- liste de contournement (*bypass*) vide : même le propriétaire doit passer par une Pull Request

![Ruleset protect-main actif, liste de contournement vide](docs/captures/q80-ruleset-protect-main.png)

## Q81 : contrôles obligatoires avant le merge

Les six contrôles de la CI sont des *required status checks* : `tests-api`, `tests-frontend` (tests), `sast`, `secrets`, `dependencies` et `images` (construction et scan d'image).

![Contrôles obligatoires du ruleset](docs/captures/q80-ruleset-checks.png)

Pour le démontrer, une Pull Request (`test/echec-volontaire`) contient un test qui échoue volontairement. Les checks `tests-api` et `sast` sont en échec, `images` est ignoré, et le bouton **Merge pull request** reste grisé : le merge est bloqué.

![Pull Request bloquée par un contrôle en échec](docs/captures/q81-pr-bloquee.png)

![Détail de la Pull Request bloquée](docs/captures/q81-pr-bloquee-detail.png)

Cette Pull Request a ensuite été fermée sans merge. Le contrôle `sast` était aussi en échec pour une raison réelle : Semgrep demandait un `cooldown` dans la configuration de Dependabot. La correction est passée par une Pull Request normale (voir Q75).

## Q82 : Conventional Commits

Les messages de commit suivent le format `type: description` :

| Type | Effet sur la version | Exemple |
|---|---|---|
| `feat:` | MINOR | `feat: automatisation des releases avec semantic-release` |
| `fix:` | PATCH | `fix: CORS restreint par défaut au frontend (alerte CodeQL)` |
| `perf:` | PATCH | `perf: Dockerfile API multi-stage (image de 325 Mo à 149 Mo)` |
| `ci:` | aucun | `ci: ajout du cooldown de 7 jours à Dependabot` |
| `test:` | aucun | `test: échec volontaire pour démontrer le blocage` |
| `docs:` | aucun | `docs: mise à jour du README` |
| `chore(deps):` | aucun | commits générés par Dependabot |

Un changement incompatible s'écrit `feat!:` (ou avec un pied de message `BREAKING CHANGE:`) et déclenche une version MAJOR.

## Q83 : Semantic Versioning

Format `MAJOR.MINOR.PATCH`. Un `fix:` ou un `perf:` incrémente le PATCH, un `feat:` le MINOR, un changement incompatible le MAJOR.

| Version | Déclenchée par | Contenu |
|---|---|---|
| v1.0.0 | `feat:` (première release) | Automatisation des releases, correction CORS |
| v1.0.1 | `perf:` (PATCH) | Dockerfile API multi-stage |

![Release v1.0.1](docs/captures/q83-release-v1.0.1.png)

## Q84 : semantic-release

Le fichier `.releaserc.json` active trois plugins : `commit-analyzer` (calcule la version à partir des commits), `release-notes-generator` (génère le changelog) et `github` (crée le tag et la release). Le workflow `.github/workflows/release.yml` se lance à chaque merge sur `main`.

Comme `main` est protégée, le robot ne commite aucun fichier : le changelog est publié dans les notes de la release.

![Release générée automatiquement (v1.0.0)](docs/captures/q84-release-v1.0.0.png)

![Exécution du workflow Release](docs/captures/q84-workflow-release.png)

---

# Section 19 : optimisation des images (Q85–89)

## Q85 : état initial

| Image | Taille (contenu) | Temps de build (`--no-cache`) | Vulnérabilités HIGH/CRITICAL (Trivy) |
|---|---|---|---|
| API (Dockerfile à un seul stage) | 325 Mo (1,22 Go sur disque) | 2 min 06 s | 12 (12 HIGH, 0 CRITICAL) |
| Frontend (déjà multi-stage, mode `standalone`) | 85,7 Mo (334 Mo sur disque) | non mesuré | non mesuré |

## Q86 : Dockerfiles multi-stage

Le Dockerfile du frontend Next.js était déjà en trois stages (`deps`, `builder`, `runner`). Celui de l'API est passé de un à trois stages :

```dockerfile
# 1) Dépendances de production uniquement
FROM node:22-alpine AS deps
WORKDIR /app
COPY package*.json ./
RUN npm ci --omit=dev && npm cache clean --force

# 2) Génération du client Prisma
FROM deps AS build
RUN apk add --no-cache openssl
COPY prisma ./prisma
RUN npx prisma generate

# 3) Image finale minimale
FROM node:22-alpine AS runtime
WORKDIR /app
ENV NODE_ENV=production
RUN apk add --no-cache openssl \
    && rm -rf /usr/local/lib/node_modules/npm /usr/local/bin/npm /usr/local/bin/npx

COPY --from=build --chown=node:node /app/node_modules ./node_modules
COPY --chown=node:node package*.json ./
COPY --chown=node:node prisma ./prisma
COPY --chown=node:node src ./src

USER node
EXPOSE 4000
CMD ["sh", "-c", "./node_modules/.bin/prisma migrate deploy && node src/server.js"]
```

Les gains viennent de trois changements :

1. `COPY --chown` remplace `RUN chown -R`, qui créait une couche dupliquant tout `node_modules`.
2. L'image finale ne contient que `node_modules`, `prisma` et `src`, sans cache npm.
3. npm et npx sont retirés de l'image finale : ils embarquent leurs propres dépendances (par exemple `brace-expansion`), source de vulnérabilités, et ne servent pas à l'exécution. Prisma est lancé directement depuis `node_modules/.bin`.

L'image a été testée avec une base PostgreSQL : les migrations s'appliquent et l'API démarre (« API démarrée sur http://localhost:4000 »).

![Pull Request du Dockerfile multi-stage](docs/captures/q86-pr-multistage-mergee.png)

## Q87 : comparaison avant / après (API)

| Indicateur | Avant | Après | Évolution |
|---|---|---|---|
| Taille (contenu) | 325 Mo | **149 Mo** | −54 % |
| Taille sur disque | 1,22 Go | **595 Mo** | −51 % |
| Temps de build (`--no-cache`) | 2 min 06 s | **1 min 02 s** | −51 % |
| Vulnérabilités HIGH/CRITICAL | 12 | **2** | −83 % |

Les temps dépendent du réseau et des couches déjà téléchargées. La baisse des vulnérabilités vient surtout du retrait de npm de l'image finale : réduire l'image réduit aussi la surface d'attaque.

## Q88 : BuildKit et Buildx

Les builds utilisent Docker Buildx avec BuildKit (builder `multiarch-host`, pilote `docker-container`, BuildKit v0.33.1).

![Version de Buildx et builders disponibles](docs/captures/q88-buildx.png)

## Q89 : image multi-architecture (amd64 et arm64)

L'émulation `arm64` est installée avec `tonistiigi/binfmt` (QEMU) :

![Émulation arm64 installée](docs/captures/q89-binfmt-arm64.png)

Construction et publication dans un registre local temporaire :

```bash
docker buildx build --builder multiarch-host \
  --platform linux/amd64,linux/arm64 \
  -t localhost:5000/devsecops-api:1.0.1 --push ./api
docker buildx imagetools inspect localhost:5000/devsecops-api:1.0.1
```

Résultat : un index OCI avec deux manifestes (`linux/amd64` et `linux/arm64`). Les deux entrées `unknown/unknown` de type `attestation-manifest` sont les attestations de provenance et de SBOM ajoutées automatiquement par BuildKit.

![Résultat de docker buildx imagetools inspect](docs/captures/q89-imagetools-inspect.png)

---

# Section 20 : registre privé Harbor (Q90–93)

## Q90 : installation de Harbor

Harbor v2.14.6 est installé avec l'installeur en ligne sur la VM, avec le scanner Trivy intégré (`./install.sh --with-trivy`). Il est accessible sur `http://192.168.190.141:8085`. Le port 8085 a été choisi car 8081 (Jenkins) et 8082 (autre application) sont déjà utilisés. Le lab utilise HTTP : Docker déclare ce registre dans `insecure-registries`. En production, il faudrait activer TLS.

![Installation de Harbor réussie](docs/captures/q90-harbor-installation.png)

![Harbor : liste des projets](docs/captures/q90-harbor-projets.png)

## Q91 : images publiées dans Harbor

| Image | Nom complet | Tag |
|---|---|---|
| API | `192.168.190.141:8085/devsecops/api` | `eca768d` (SHA du commit) |
| API optimisée | `192.168.190.141:8085/devsecops/api` | `multistage` |
| Frontend | `192.168.190.141:8085/devsecops/portfolio` | `eca768d` (SHA du commit) |
| API (publiée par Jenkins) | `192.168.190.141:8085/devsecops/api` | `bafdf66` (SHA du commit) |
| Frontend (publié par Jenkins) | `192.168.190.141:8085/devsecops/portfolio` | `bafdf66` (SHA du commit) |

![Dépôts du projet devsecops](docs/captures/q91-harbor-depots.png)

### Publication automatique depuis Jenkins

Le `Jenkinsfile` contient une étape `Push Harbor`, placée **après Trivy** : les images ne sont envoyées que si le scan n'a trouvé aucune vulnérabilité critique. L'étape utilise l'identifiant Jenkins `harbor-robot` (type nom d'utilisateur / mot de passe) avec `withCredentials`, donc le secret est masqué dans les journaux et n'apparaît jamais dans le dépôt. Les images sont taguées avec le SHA court du commit, puis envoyées dans `192.168.190.141:8085/devsecops/`, et la session Docker est fermée à la fin (`docker logout`).

```groovy
stage('Push Harbor') {
  steps {
    withCredentials([usernamePassword(credentialsId: 'harbor-robot', usernameVariable: 'HARBOR_USER', passwordVariable: 'HARBOR_PASS')]) {
      sh '''
        set -e
        REG=192.168.190.141:8085/devsecops
        echo "$HARBOR_PASS" | docker login 192.168.190.141:8085 -u "$HARBOR_USER" --password-stdin
        trap 'docker logout 192.168.190.141:8085' EXIT
        docker tag devsecops-portfolio:$SHA $REG/portfolio:$SHA
        docker tag devsecops-api:$SHA $REG/api:$SHA
        docker push $REG/portfolio:$SHA
        docker push $REG/api:$SHA
      '''
    }
  }
}
```

Le build #14 (commit `bafdf66`) est entièrement vert jusqu'à `Push Harbor`. L'étape Dependency-Check est orange : elle est non bloquante et n'a pas pu mettre à jour sa base NVD à cause du réseau lent de la VM.

![Identifiant Jenkins harbor-robot (secret masqué)](docs/captures/q91-jenkins-credential.png)

![Build Jenkins #14 sur le commit bafdf66](docs/captures/q91-jenkins-build-14.png)

![Pipeline Jenkins avec l'étape Push Harbor](docs/captures/q91-jenkins-push-harbor.png)

![Image bafdf66 publiée dans Harbor par Jenkins](docs/captures/q91-harbor-sha.png)

## Q92 : permissions RBAC

- Projet `devsecops` **privé** (aucun téléchargement anonyme).
- Utilisateur `developpeur` avec le rôle **Développeur** (peut envoyer et télécharger des images, sans droits d'administration).
- Compte robot `robot$devsecops+pipeline` pour le pipeline : droits **Lister, Pull et Push** sur les dépôts uniquement (pas de suppression), expiration à 30 jours. Son secret est stocké dans un identifiant Jenkins (`harbor-robot`), jamais dans le dépôt.

![Compte robot du pipeline](docs/captures/q92-harbor-robot.png)

## Q93 : scan automatique Harbor et comparaison avec Trivy

Le scan automatique à l'envoi est activé dans la configuration du projet. Harbor utilise Trivy, la même base de vulnérabilités que le pipeline.

![Résultat du scan de l'image API](docs/captures/q93-harbor-scan-artefact.png)

![Détail des vulnérabilités](docs/captures/q93-harbor-scan-details.png)

| | Pipeline (Trivy) | Harbor (Trivy) |
|---|---|---|
| Filtre de gravité | `CRITICAL` uniquement, bloque le build | Toutes gravités affichées |
| Résultat sur `api:eca768d` | 0 critique, le build passe | 25 vulnérabilités au total, gravité maximale **Haute**, aucune critique |
| Moment du scan | Avant la livraison | Après la publication, à chaque envoi |

Les deux outils sont d'accord (aucune vulnérabilité critique). La différence de nombre vient du filtre de gravité, pas du moteur. Les paquets concernés sont `brace-expansion` (embarqué dans npm), `body-parser` et `deepmerge-ts`.

### Comparaison avant/après le multi-stage

| Image | Taille | Vulnérabilités | Corrigeables |
|---|---|---|---|
| `api:eca768d` (Dockerfile mono-étape) | 309,68 MiB | 25 | 25 |
| `api:multistage` (Dockerfile en 3 étapes) | 141,70 MiB | 2 (Haute, 0 critique) | 2 |
| `api:bafdf66` (construite par Jenkins) | 141,70 MiB | 2 | 2 |

Le build multi-étapes réduit l'image de plus de moitié et fait passer les vulnérabilités de 25 à 2, parce que l'image finale ne contient plus npm, les outils de build ni les dépendances de développement. Moins de composants installés signifie une surface d'attaque plus petite. La colonne **Signé** est encore rouge pour toutes les images : la signature est traitée dans la section 21.

![Harbor : avant/après le multi-stage](docs/captures/q93-harbor-avant-apres.png)

## Q94 : politique de rétention des tags

Une règle de rétention est définie sur le projet `devsecops` : **garder les images poussées dans les 30 derniers jours** (tous dépôts, tous tags, y compris les non taguées). Les anciens artefacts sont ainsi supprimés automatiquement et le disque de la VM ne se remplit pas. La règle a été vérifiée avec **Tester l'exécution** (dry run) : l'exécution se termine en `Success` sans rien supprimer, car toutes les images ont moins de 30 jours.

![Règle de rétention et exécution de test](docs/captures/q94-harbor-retention.png)

## Q95 : GHCR ou Harbor ?

| Critère | GHCR (GitHub Container Registry) | Harbor |
|---|---|---|
| Hébergement | Géré par GitHub, rien à installer | Auto-hébergé (ici sur la VM) |
| Maintenance | Aucune | Mises à jour, sauvegardes, disque et réseau à gérer |
| Scan de vulnérabilités | Outils externes (Trivy dans la CI) | Intégré (Trivy), scan automatique à l'envoi |
| SBOM | Outils externes (Syft) | Génération intégrée |
| Contrôle d'accès | Lié aux permissions GitHub | RBAC propre, comptes robot, projets privés |
| Rétention / nettoyage | Limité | Règles de rétention de tags |
| Politiques de déploiement | Aucune | Blocage des images vulnérables ou non signées |
| Données | Chez GitHub | Chez nous (utile en environnement isolé) |

**Choix :** GHCR convient pour publier rapidement des images liées à un dépôt GitHub. Harbor est préférable quand on veut garder les images en interne et appliquer ses propres politiques (scan, rétention, signature obligatoire). Dans ce projet, Harbor est le registre de référence parce qu'il applique ces politiques de sécurité dans le registre lui-même.

# Section 21 : Software Supply Chain (Q96 à Q105)

Cette section protège la chaîne qui va du code à l'image déployée : on sait **ce qu'il y a dans une image** (SBOM), **qui l'a produite** (signature et provenance) et on **refuse tout ce qui n'est pas signé**.

```mermaid
flowchart LR
  A[Commit GitHub] --> B[Jenkins : tests et scans]
  B --> C[Build des images]
  C --> D[Trivy]
  D --> E[Push vers Harbor]
  E --> F[SBOM Syft<br/>SPDX JSON]
  E --> G[Signature Cosign<br/>puis cosign verify]
  F --> H[(Artefacts Jenkins<br/>et release GitHub)]
  G --> I[Harbor<br/>Cosign : seulement les images vérifiées]
  I -->|signée| J[pull autorisé]
  I -->|non signée| K[412 refusé]
  A --> L[GitHub Actions<br/>attestation de provenance SLSA]
```

## Q96 : SBOM de chaque image avec Syft

Un SBOM (Software Bill of Materials) est l'inventaire de tout ce que contient une image : paquets système, dépendances npm, versions. Il sert à savoir très vite si une image contient une bibliothèque touchée par une nouvelle vulnérabilité.

L'étape `SBOM Syft` du `Jenkinsfile` s'exécute après `Push Harbor`. Syft tourne dans son image Docker officielle (rien à installer sur Jenkins) et lit les images construites via le socket Docker de l'hôte. Le format est **SPDX JSON**.

```groovy
stage('SBOM Syft') {
  steps {
    sh '''
      mkdir -p sbom
      for img in api portfolio; do
        docker run --rm -v /var/run/docker.sock:/var/run/docker.sock \
          anchore/syft:latest devsecops-$img:$SHA -o spdx-json > sbom/$img-$SHA.spdx.json
      done
    '''
    archiveArtifacts artifacts: 'sbom/*.json', fingerprint: true
  }
}
```

Pour l'image de l'API, Syft recense **134 paquets** (par exemple `@prisma/client 6.19.3`, `alpine-baselayout`, `apk-tools`).

![SBOM de l'API généré par Syft : 134 paquets](docs/captures/q96-syft-sbom.png)

![Étape SBOM Syft dans le pipeline Jenkins (build #17)](docs/captures/q96-jenkins-sbom-stage.png)

## Q97 : SBOM conservé comme artefact du pipeline

La directive `archiveArtifacts` de l'étape précédente garde les fichiers avec le build, et `fingerprint: true` enregistre leur empreinte numérique. Le build #17 (commit `ffca5e6`) conserve `api-ffca5e6.spdx.json` (368 Kio) et `portfolio-ffca5e6.spdx.json` (798 Kio), téléchargeables depuis la page du build.

![SBOM archivés par le build Jenkins #17](docs/captures/q96-jenkins-artefacts.png)

## Q98 : SBOM attachés à la release GitHub

Les deux fichiers SBOM sont attachés à la release **v1.0.1** : ils sont ainsi publiés avec la version, et on peut les récupérer longtemps après la disparition du build Jenkins. Cet ajout a été fait manuellement dans ce lab. Dans un vrai projet, on l'automatiserait dans le workflow de release (étape qui télécharge ou génère le SBOM puis le publie avec `gh release upload`).

![Release v1.0.1 avec les deux SBOM en assets](docs/captures/q96-release-sbom.png)

## Q99 : signature des images avec Cosign

Cosign (projet Sigstore) signe une image **par son empreinte** (`sha256:...`) : la signature est stockée dans le registre, à côté de l'image. Ici on utilise une **paire de clés** :

- `cosign.key` (clé privée, protégée par un mot de passe) reste sur la VM et dans Jenkins. Elle n'est jamais dans Git.
- `cosign.pub` (clé publique) est dans le dépôt : elle sert à vérifier.

```bash
cosign generate-key-pair
cosign sign --key cosign.key \
  --use-signing-config=false --tlog-upload=false --new-bundle-format=false \
  --allow-http-registry --allow-insecure-registry \
  192.168.190.141:8085/devsecops/portfolio@sha256:...
```

Les options viennent du contexte du lab : registre en HTTP, aucune publication dans le journal de transparence public (Rekor) puisque tout reste hors ligne, et `--new-bundle-format=false` parce que Harbor ne reconnaît la signature (colonne **Signé**) que dans l'ancien format. La capture montre aussi l'avertissement de Cosign qui recommande de signer par empreinte plutôt que par tag : c'est ce que fait le pipeline.

![Installation de Cosign](docs/captures/q97-cosign-install.png)

![Signature puis vérification de l'image portfolio](docs/captures/q97-q98-cosign-sign-verify.png)

![Harbor : l'image est marquée Signée (coche verte)](docs/captures/q97-harbor-signe.png)

## Q100 : vérification avec `cosign verify`

```bash
cosign verify --key cosign.pub --insecure-ignore-tlog \
  --allow-http-registry --allow-insecure-registry \
  192.168.190.141:8085/devsecops/portfolio:ffca5e6
```

Cosign confirme que les « claims » sont valides et que la signature est vérifiée avec la clé publique indiquée, puis affiche l'empreinte de l'image (`sha256:abe68c87...`). L'option `--insecure-ignore-tlog` est nécessaire parce qu'aucune entrée n'a été publiée dans Rekor : on perd la preuve publique d'horodatage, ce qui est acceptable pour un lab isolé mais à éviter en production.

La capture de la question précédente (`q97-q98-cosign-sign-verify`) montre cette vérification réussie.

## Q101 : attestations de build avec GitHub Actions

Le workflow `.github/workflows/provenance.yml` construit l'image de l'API, la publie sur GHCR (`ghcr.io/soulaymahableni/devsecops-api`) puis appelle `actions/attest-build-provenance`. Il demande les permissions minimales nécessaires : `contents: read`, `packages: write`, `id-token: write` (identité OIDC pour la signature) et `attestations: write`. Toutes les actions sont épinglées par SHA de commit (voir Q77).

Le run `Provenance #1` (déclenché à la main, `workflow_dispatch`) réussit en 57 s et crée l'attestation `#63995420`.

![Workflow Provenance réussi : attestation créée](docs/captures/q99-workflow-attest.png)

![Liste des attestations du dépôt](docs/captures/q99-github-attestation.png)

## Q102 : provenance des artefacts

La **provenance** est la preuve de l'origine d'un artefact : quel dépôt, quel commit, quel workflow, quel déclencheur, quelle empreinte. Elle répond à « d'où vient exactement cette image, et a-t-elle été construite par mon pipeline ? ».

L'attestation `https://slsa.dev/provenance/v1` indique ici : commit `48fdd4f46ed00aa2bf68d54fbac11066c416004d`, fichier de workflow `.github/workflows/provenance.yml@refs/heads/main`, déclencheur `workflow_dispatch`, et l'identité du signataire (le workflow lui-même).

![Détail de l'attestation de provenance](docs/captures/q100-attestation-detail.png)

On vérifie la provenance d'une image avec la CLI GitHub :

```bash
gh attestation verify oci://ghcr.io/soulaymahableni/devsecops-api:48fdd4f46ed00aa2bf68d54fbac11066c416004d \
  --owner soulaymahableni
```

![Vérification de la provenance avec gh attestation verify](docs/captures/q100-gh-attestation-verify.png)

## Q103 : SLSA et in-toto

**SLSA** (Supply-chain Levels for Software Artifacts) est une échelle de maturité de la construction des logiciels. Pour la partie « Build » :

| Niveau | Exigence |
|---|---|
| Build L1 | La provenance existe (même non signée) |
| Build L2 | Construction sur une plateforme dédiée, provenance **signée** par cette plateforme |
| Build L3 | Construction isolée, clés de signature inaccessibles aux étapes du build |

**in-toto** est le cadre qui décrit les étapes de la chaîne et produit des déclarations signées (« statements »). L'attestation GitHub est justement une déclaration in-toto dont le contenu (« predicate ») est une provenance SLSA.

**Notre position :**

- Image `devsecops-api` construite par GitHub Actions : **SLSA Build L2** (plateforme hébergée, provenance signée).
- Pipeline Jenkins : entre L1 et L2. Les images sont signées avec notre clé, mais Jenkins est auto-hébergé, ne produit pas d'attestation de provenance et utilise le socket Docker de l'hôte (build non isolé). Le niveau L3 n'est donc pas atteint.

## Q104 : refuser une image non signée

Deux protections se complètent :

**1. Harbor refuse de servir une image non signée.** Dans le projet `devsecops`, l'option **Configuration, Déploiement de sécurité, Cosign : autoriser uniquement les images vérifiées** est activée. Un `docker pull` d'une image sans signature est refusé par `412 Precondition Failed`, alors qu'une image signée est téléchargée normalement.

![Pull d'une image non signée : refusé (412)](docs/captures/q102-pull-refuse.png)

![Pull d'une image signée : accepté](docs/captures/q102-pull-ok.png)

**2. Le pipeline signe et vérifie à chaque build.** L'étape `Sign Cosign` s'exécute après `SBOM Syft`. Elle utilise trois identifiants Jenkins : `harbor-robot` (accès au registre), `cosign-key` (clé privée, type fichier secret) et `cosign-password` (mot de passe, type texte secret). Elle signe les deux images puis lance `cosign verify` avec `cosign.pub`. Jenkins exécute `sh` avec l'option `-e` : si la vérification échoue, l'étape et le build deviennent rouges et rien n'est livré.

```groovy
stage('Sign Cosign') {
  steps {
    withCredentials([
      usernamePassword(credentialsId: 'harbor-robot', usernameVariable: 'HARBOR_USER', passwordVariable: 'HARBOR_PASS'),
      file(credentialsId: 'cosign-key', variable: 'COSIGN_KEY_FILE'),
      string(credentialsId: 'cosign-password', variable: 'COSIGN_PASSWORD')
    ]) {
      sh '''
        export PATH=$PATH:/var/jenkins_home/bin
        export DOCKER_CONFIG=$(mktemp -d)
        REG=192.168.190.141:8085
        echo "$HARBOR_PASS" | docker login $REG -u "$HARBOR_USER" --password-stdin
        for img in api portfolio; do
          DIGEST=$(grep -o 'digest: sha256:[a-f0-9]*' push-$img.log | tail -1 | awk '{print $2}')
          cosign sign --key "$COSIGN_KEY_FILE" --use-signing-config=false --tlog-upload=false \
            --new-bundle-format=false --allow-http-registry --allow-insecure-registry \
            $REG/devsecops/$img@$DIGEST
          cosign verify --key cosign.pub --insecure-ignore-tlog \
            --allow-http-registry --allow-insecure-registry $REG/devsecops/$img@$DIGEST
        done
      '''
    }
  }
}
```

Un détail technique : l'empreinte (`DIGEST`) est lue dans la sortie du `docker push` (fichiers `push-api.log` et `push-portfolio.log`), car une fois l'option Cosign activée, Harbor refuse même de répondre à une requête sur une image non signée : on ne peut donc pas lui demander l'empreinte avant de signer.

Le build #22 se termine en `SUCCESS` avec la vérification de l'image `portfolio` réussie. Les clés ne sont jamais dans le dépôt : la liste des identifiants n'affiche que leurs noms.

![Identifiants Jenkins pour Cosign (noms seulement)](docs/captures/q103-jenkins-credentials-cosign.png)

![Étape Sign Cosign du pipeline](docs/captures/q103-jenkins-sign-cosign.png)

![Console Jenkins : signature vérifiée avec la clé publique](docs/captures/q103-console-verify.png)

![Harbor : api signé par Jenkins (tag 3fc594c)](docs/captures/q103-harbor-signe-jenkins.png)

![Harbor : portfolio signé par Jenkins (tag 3fc594c)](docs/captures/q103-harbor-signe-jenkins-portfolio.png)

## Q105 : simulation d'une attaque sur la chaîne d'approvisionnement

**Scénario :** un attaquant qui dispose d'un accès en écriture au registre remplace l'image légitime par une version piégée en **réutilisant le même tag** (`demo`). Une signature est liée à l'**empreinte** du contenu, pas au nom du tag : l'image piégée ne peut donc pas hériter de la signature.

**1. L'image légitime et signée** est publiée sous le tag `demo` (empreinte `sha256:3e82d5ee...`), puis téléchargée sans problème.

![Image légitime : push et pull réussis](docs/captures/q105-1-image-legitime.png)

**2. L'attaque.** Une image piégée (base `alpine:3.20` contenant un fichier `/backdoor.txt`) est envoyée sous le même tag `demo` :

```bash
printf 'FROM alpine:3.20\nRUN echo "code malveillant" > /backdoor.txt\nCMD ["sh"]\n' > Dockerfile
docker build -t 192.168.190.141:8085/devsecops/api:demo .
docker push 192.168.190.141:8085/devsecops/api:demo
```

Le push réussit (l'attaquant a des droits d'écriture). Dans Harbor, `demo` pointe maintenant vers un nouvel artefact `sha256:3243d4d8` (3,47 Mio) avec la colonne **Signé** rouge, alors que l'artefact légitime `3e82d5ee` a perdu ce tag mais reste signé.

![Le tag demo écrasé par l'image piégée (non signée)](docs/captures/q105-2-tag-ecrase.png)

**3. La défense.** La victime essaie de déployer `api:demo` :

```text
$ docker pull 192.168.190.141:8085/devsecops/api:demo
Error response from daemon: unknown: failed to resolve reference
"192.168.190.141:8085/devsecops/api:demo": unexpected status from HEAD request to
http://192.168.190.141:8085/v2/devsecops/api/manifests/demo: 412 Precondition Failed
```

Le message est identique à celui de la capture `q102-pull-refuse` (Q104) : même mécanisme, Harbor répond `412` à toute image non signée.

Cosign arrive à la même conclusion :

```text
$ cosign verify --key cosign.pub --insecure-ignore-tlog ... 192.168.190.141:8085/devsecops/api:demo
Error: no signatures found
```

![cosign verify : aucune signature trouvée](docs/captures/q105-4-cosign-verify-echec.png)

L'artefact piégé a ensuite été supprimé de Harbor.

![Harbor nettoyé : l'artefact piégé a disparu](docs/captures/q105-5-harbor-nettoye.png)

**Conclusion et limites.**

- Harbor et la vérification Cosign du pipeline bloquent bien la livraison d'une image non signée, même quand le tag est réutilisé.
- À notre connaissance, l'option Harbor contrôle **la présence** d'une signature, pas l'identité du signataire : un attaquant qui pourrait pousser une image **et** une signature faite avec sa propre clé passerait ce premier filtre. C'est pour cela que la vérification du pipeline avec **notre** clé publique (`cosign verify --key cosign.pub`) reste indispensable avant tout déploiement.
- Le cas d'une **dépendance compromise** est couvert par d'autres étapes du pipeline : `npm audit` et Dependency-Check (vulnérabilités connues), Trivy (image), Gitleaks (secrets) et le SBOM, qui permet de retrouver rapidement les images concernées.
- Améliorations possibles : rotation de la clé Cosign, signature « keyless » avec une identité OIDC, publication dans Rekor, TLS sur Harbor.

---

# Section 22 : AWS en local avec Floci (Q106 à Q117)

Pour travailler avec des services AWS (S3, SQS, DynamoDB, Lambda, Secrets Manager) sans compte ni coût, on utilise **Floci**, un émulateur AWS local sous licence MIT. Il écoute sur le port `4566` et répond à la même API qu'AWS : le code et l'AWS CLI ne changent que par l'URL d'endpoint.

```mermaid
flowchart LR
  U[Navigateur] --> P[Portfolio Next.js]
  P --> A[API Express]
  A --> D[(PostgreSQL)]
  A -->|archive le message| S3[S3 : contact-archives]
  A -->|notification| SQS[SQS : contact-notifications]
  subgraph Floci [Floci : localhost:4566]
    S3
    SQS
  end
  T[Terraform / Ansible] -->|crée les ressources| Floci
```

## Q106 : installer et démarrer Floci
Floci tourne dans un conteneur Docker, avec le socket Docker monté pour pouvoir lancer Lambda dans de vrais conteneurs. Il est aussi déclaré comme service `floci` dans `docker-compose.yml`, avec un healthcheck sur `/_floci/health`.

```bash
docker compose up -d floci
docker ps --filter name=floci
curl -s http://localhost:4566/_floci/health
```
![Floci démarré](docs/captures/q106-floci-docker-ps.png)

## Q107 : configurer l'AWS CLI vers Floci
L'AWS CLI v2 (installateur officiel) utilise un profil `floci` avec de fausses clés (`test`/`test`) et l'option `--endpoint-url`. Un alias évite de la répéter :

```bash
aws configure --profile floci          # clés : test / test, région us-east-1
alias awsf='aws --profile floci --endpoint-url http://localhost:4566'
awsf sts get-caller-identity
```
![AWS CLI vers Floci](docs/captures/q107-aws-cli-floci.png)

## Q108 : créer un bucket S3
```bash
awsf s3 mb s3://demo-bucket
awsf s3 ls
```
![Bucket S3](docs/captures/q108-s3-bucket.png)

## Q109 : envoyer et récupérer un fichier
```bash
echo "bonjour floci" > hello.txt
awsf s3 cp hello.txt s3://demo-bucket/hello.txt
awsf s3 cp s3://demo-bucket/hello.txt retour.txt && cat retour.txt
```
![Upload et download S3](docs/captures/q109-s3-upload-download.png)

## Q110 : file SQS
```bash
awsf sqs create-queue --queue-name demo-queue
awsf sqs send-message --queue-url http://localhost:4566/000000000000/demo-queue --message-body "salut"
awsf sqs receive-message --queue-url http://localhost:4566/000000000000/demo-queue
```
![SQS : envoi et réception](docs/captures/q110-sqs.png)

## Q111 : table DynamoDB
```bash
awsf dynamodb create-table --table-name demo-table \
  --attribute-definitions AttributeName=id,AttributeType=S \
  --key-schema AttributeName=id,KeyType=HASH --billing-mode PAY_PER_REQUEST
awsf dynamodb put-item --table-name demo-table --item '{"id":{"S":"1"}}'
awsf dynamodb scan --table-name demo-table
```
![DynamoDB](docs/captures/q111-dynamodb.png)

## Q112 : fonction Lambda
La fonction est zippée puis déployée ; Floci l'exécute dans un vrai conteneur (la première invocation est plus lente, le temps de télécharger l'image d'exécution).

![Lambda](docs/captures/q112-lambda.png)

## Q113 : Secrets Manager
```bash
awsf secretsmanager create-secret --name demo/secret --secret-string "valeur-de-test"
awsf secretsmanager get-secret-value --secret-id demo/secret
```
![Secrets Manager](docs/captures/q113-secrets-manager.png)

## Q114 : l'API utilise Floci
À chaque message de contact, l'API (`api/src/aws.js`) :
1. enregistre le message dans PostgreSQL ;
2. l'archive dans S3 (`messages/<id>.json`) ;
3. publie une notification dans SQS (`contact.received`).

L'intégration n'est active que si `AWS_ENDPOINT_URL` est défini ; sinon l'API fonctionne comme avant. Elle est « au mieux » : si Floci est indisponible, le message reste enregistré et la réponse indique `"notification":"échec"` (ou `"désactivée"`). Les noms du bucket et de la file viennent de `CONTACT_BUCKET_NAME` et `CONTACT_QUEUE_NAME`.

## Q115 : tests
- Tests unitaires (`api/tests/aws.test.js`) : le SDK est simulé, aucun réseau.
- Test d'intégration (`npm run test:integration`) : un vrai message est envoyé à l'API, puis on relit l'objet dans S3 et le message dans SQS sur Floci.

## Q116 : Floci dans GitHub Actions
Le job `tests-integration-floci` lance Floci comme conteneur de service, **épinglé par digest** pour que la CI soit reproductible, puis exécute le test d'intégration.

![GitHub Actions avec Floci](docs/captures/q116-actions-floci.png)

## Q117 : Floci, LocalStack, moto ou vrai AWS ?

| Critère | Floci | LocalStack Community | moto | AWS réel |
|---|---|---|---|---|
| Licence | MIT | Fin de l'édition Community libre le 23 mars 2026 : compte et jeton exigés, offre gratuite non commerciale | Apache 2.0 | Propriétaire |
| Usage | Serveur local, port 4566 | Serveur local | Surtout bibliothèque de tests Python | Cloud |
| Services utilisés ici | S3, SQS, DynamoDB, Secrets Manager, KMS, Lambda | Idem (selon l'offre) | Beaucoup, simulés en mémoire | Tous |
| Coût | Gratuit | Gratuit limité | Gratuit | Payant |
| Fidélité | Bonne pour le développement | Bonne | Moyenne | Référence |

Choix : **Floci**, car il est libre, sans compte, léger, et compatible avec Terraform et l'AWS CLI. Limite : c'est un émulateur, donc les comportements fins (IAM, délais, quotas) peuvent différer d'AWS : on ne remplace pas un test final sur un vrai compte.

---

# Section 23 : Terraform, les bases (Q118 à Q123)

Terraform décrit l'infrastructure dans des fichiers `.tf` : on écrit l'état voulu, Terraform compare avec l'existant (`plan`) puis applique la différence (`apply`).

## Q118 : version de Terraform
Terraform 1.17.1, fournisseur `hashicorp/aws` 6.72.0.

![terraform version](docs/captures/q118-terraform-version.png)

## Q119 : premiers fichiers
`terraform/intro/` contient `providers.tf` (le fournisseur AWS pointé sur Floci par un bloc `endpoints`, avec les options `skip_*` et `s3_use_path_style`), `variables.tf`, `main.tf` (bucket, file, table) et `outputs.tf`.

![Fichiers Terraform](docs/captures/q119-terraform-fichiers.png)

## Q120 : init, validate, plan
```bash
terraform init
terraform validate
terraform plan
```
Un cache de plugins (`plugin_cache_dir` dans `~/.terraformrc`) évite de retélécharger le fournisseur à chaque dossier (important : le disque de la VM est limité).

![init et validate](docs/captures/q120-terraform-init-validate.png)
![plan](docs/captures/q120-terraform-plan.png)

## Q121 : apply
![apply](docs/captures/q121-terraform-apply.png)

## Q122 : vérification avec l'AWS CLI
Les ressources créées par Terraform sont relues avec `awsf` (bucket, file, table) : Terraform et la CLI parlent au même Floci.

![Vérification](docs/captures/q122-verification-aws-cli.png)

## Q123 : destroy
`terraform destroy` supprime toutes les ressources déclarées.

![destroy](docs/captures/q123-terraform-destroy.png)

---

# Section 24 : Terraform avancé (Q124 à Q133)

## Q124 : module réutilisable
`terraform/modules/app-infra` crée, pour un projet et un environnement donnés : une clé KMS (avec rotation), un bucket S3 (accès public bloqué, chiffrement KMS, versioning optionnel), une file SQS chiffrée et une table DynamoDB chiffrée avec la clé KMS.

![Arborescence des modules](docs/captures/q124-modules-arborescence.png)

## Q125 : environnements dev, staging, prod
Chaque dossier `terraform/envs/<env>` appelle le même module avec des valeurs différentes.

| Environnement | Rétention SQS | Versioning S3 |
|---|---|---|
| dev | 1 jour | non |
| staging | 4 jours | non |
| prod | 14 jours | oui |

![Environnements](docs/captures/q125-environnements.png)

## Q126 : le fichier d'état (state)
Le *state* est la mémoire de Terraform : il relie chaque ressource écrite dans le code à la ressource réelle (identifiants, attributs). Sans lui, Terraform ne saurait pas ce qui existe déjà et recréerait tout. Il peut contenir des valeurs sensibles : il ne se commit jamais (`*.tfstate` est dans `.gitignore`) et se stocke dans un backend distant protégé.

## Q127 : backend S3 distant
Le state de chaque environnement est stocké dans le bucket `tfstate` (clé `<env>/terraform.tfstate`). La configuration est partielle : `terraform/backend.hcl` contient les paramètres communs, et la clé est dans `backend.tf` de chaque environnement.

```bash
terraform init -backend-config=../../backend.hcl
```
![Backend S3](docs/captures/q127-backend-s3.png)

## Q128 : verrouillage du state
Une table DynamoDB `tf-locks` empêche deux exécutions simultanées. Preuve : pendant qu'un `apply` attend sa confirmation, un second `terraform plan` échoue avec `Error acquiring the state lock`.

Remarque : le paramètre `dynamodb_table` est déprécié au profit de `use_lockfile` (verrou dans S3 lui-même). Il reste utilisé ici parce que Floci émule DynamoDB et que le verrou y est facile à observer.

![Verrou du state](docs/captures/q128-verrou-state.png)

## Q129 : analyse de sécurité du code Terraform
Trois outils ont été essayés : **Trivy** (retenu en CI, bloquant sur HIGH et CRITICAL), **Semgrep** (déjà dans le job `sast`) et **Checkov** (9 alertes, trop bruyant, non retenu). Corrections apportées au module : chiffrement KMS de la table DynamoDB, SQS chiffrée, accès public bloqué sur S3. Une seule exception volontaire, documentée par `nosemgrep` avec justification, dans le dossier de démonstration `terraform/intro`.

Le job `iac-scan` du workflow `ci.yml` lance Trivy sur `terraform/` (en ignorant `terraform/intro` et les dossiers `.terraform`).

![Trivy OK](docs/captures/q129-trivy-ok.png)
![iac-scan vert dans Actions](docs/captures/q129-actions-iac-scan-vert.png)
![Vérification de sécurité](docs/captures/q129-verification-securite.png)

## Q130 : une erreur de configuration est bloquée
On introduit volontairement une mauvaise configuration (sur une branche de démonstration jamais fusionnée) : Trivy la détecte en local, le job `iac-scan` échoue et la pull request ne peut pas être fusionnée.

![Trivy local en échec](docs/captures/q130-trivy-local-echec.png)
![Pipeline en échec](docs/captures/q130-pipeline-iac-echoue.png)
![Journal du job iac-scan](docs/captures/q130-iac-scan-journal.png)

## Q131 : OpenTofu
OpenTofu 1.13.9 est un fork libre de Terraform (géré par la Linux Foundation). Le même code HCL fonctionne : `terraform/envs/tofu` utilise le module sans modification.

| | Terraform | OpenTofu |
|---|---|---|
| Licence | BSL (source disponible) | MPL 2.0 (open source) |
| Gouvernance | HashiCorp | Linux Foundation |
| Syntaxe | HCL | HCL (compatible) |
| Commande | `terraform` | `tofu` |

![tofu version](docs/captures/q131-tofu-version.png)
![tofu apply](docs/captures/q131-opentofu-apply.png)

## Q132 : Terragrunt
Terragrunt (v1.2.1, qui utilise `tofu`) évite de répéter la configuration : `terraform/terragrunt/root.hcl` définit une seule fois le backend et le fournisseur, et chaque environnement (`dev`, `staging`, `prod`) ne contient qu'un petit `terragrunt.hcl` avec ses valeurs.

![Arborescence Terragrunt](docs/captures/q132-terragrunt-arborescence.png)
![terragrunt apply](docs/captures/q132-terragrunt-apply.png)
![Vérification](docs/captures/q132-terragrunt-verification.png)

## Q133 : Pulumi, Terraform et OpenTofu
Pulumi décrit la même infrastructure en Python (`pulumi/__main__.py` : un fournisseur Floci et un bucket S3), avec un état local.

| | Terraform | OpenTofu | Pulumi |
|---|---|---|---|
| Langage | HCL | HCL | Python, TypeScript, Go… |
| Licence | BSL | MPL 2.0 | Apache 2.0 |
| État | fichier ou backend distant | idem | local ou service Pulumi |
| Écosystème | le plus grand | compatible Terraform | grand, plus récent |
| Points forts | standard, nombreux modules | libre, compatible | vrais langages, boucles et tests |

![Pulumi version](docs/captures/q133-pulumi-version.png)
![pulumi up](docs/captures/q133-pulumi-up.png)
![Vérification](docs/captures/q133-pulumi-verification.png)

---

# Section 25 : Terraform et Ansible (Q134 à Q135)

## Q134 : Terraform, puis Ansible, puis Docker
Terraform crée l'infrastructure, **Ansible la configure et déploie la pile**, Docker Compose exécute les conteneurs.

```mermaid
flowchart LR
  R[automation/rebuild.sh] --> F[1. Floci démarre]
  F --> T[2. Terraform<br/>envs/platform]
  T -->|tf.json : noms du bucket et de la file| AN[3. Ansible<br/>deploy.yml]
  AN -->|docker compose up --build| DK[Conteneurs :<br/>db, api, portfolio]
  DK --> TEST[4. Test de bout en bout]
  T -.-> FL[(Floci : S3, SQS, DynamoDB, KMS)]
  DK -.->|API écrit dans S3 et SQS| FL
```

- `terraform/envs/platform` crée bucket, file, table et clé KMS, et exporte leurs noms (`terraform output -json`).
- `automation/ansible/deploy.yml` lit ces sorties et lance `docker compose up -d --build` avec `CONTACT_BUCKET_NAME` et `CONTACT_QUEUE_NAME`, puis attend que l'API réponde.
- Le test de fin envoie un message de contact : la réponse `"notification":"envoyée"` prouve que l'API écrit dans les ressources créées par Terraform.

Choix : **Docker Compose** plutôt que K3s, car la VM n'a qu'environ 5 Go de RAM.

![Conteneurs en marche](docs/captures/q134-docker-ps.png)
![Reconstruction automatique](docs/captures/q134-rebuild-sortie.png)

## Q135 : tout détruire et tout reconstruire par script
```bash
./automation/destroy.sh      # terraform destroy, docker compose down -v
./automation/rebuild.sh      # Floci, Terraform, Ansible, test
```
Aucune étape manuelle : le bucket du state et la table de verrou sont recréés par le script, et le bucket applicatif peut être supprimé même s'il contient des messages (`force_destroy`).

| Mesure | Résultat |
|---|---|
| Reconstruction complète (images déjà en cache) | **63 s** |
| Première reconstruction (construction des images) | 122 s |

![Reconstruction chronométrée](docs/captures/q134-rebuild-sortie.png)

---

# Activité 7 : Kubernetes avec K3s (sections 26 à 35, Q136 à Q189)

Cette activité déploie le portfolio (frontend Next.js, API Express, PostgreSQL) sur un cluster **K3s** monté sur la VM Ubuntu 26.04 (`automatisation`, `192.168.190.141`), puis le sécurise couche par couche : secrets, HTTPS, droits, réseau, politiques, scan et détection à l'exécution.

```mermaid
flowchart LR
  B[Navigateur<br/>https://portfolio.local] -->|443| T[Traefik Ingress<br/>cert-manager TLS]
  T -->|/| F[frontend<br/>Next.js uid 100]
  T -->|/api| A[api<br/>Express uid 1000]
  F -->|http://api:4000| A
  A -->|postgres:5432| P[(postgres<br/>PVC 1Gi)]
  subgraph ns[namespace portfolio]
    F
    A
    P
  end
  K[Kyverno] -. admission .-> ns
  N[NetworkPolicies] -. réseau .-> ns
  R[RBAC + PSS] -. droits .-> ns
```

Les manifests sont dans `k8s/`, l'automatisation dans `ansible/k3s/` et `automation/`, les politiques dans `k8s/policies/`.

## Tableau d'avancement de l'activité 7

| Section | Questions | Sujet | État |
|---|---|---|---|
| 26 | Q136 à Q143 | K3s, premiers objets, NodePort | Fait |
| 27 | Q144 à Q146 | Ansible, Vagrant, reconstruction du cluster | Q144 et Q146 faits, **Q145 non exécuté** (VT-x) |
| 28 | Q147 à Q152 | ConfigMap, Secret, PVC, Ingress | Fait |
| 29 | Q153 à Q155 | HTTPS avec cert-manager | Fait |
| 30 | Q156 à Q160 | Ressources, sondes, HPA | Fait |
| 31 | Q161 à Q166 | RBAC, securityContext, Pod Security Standards | Fait |
| 32 | Q167 à Q170 | NetworkPolicies, Cilium | Q167 à Q169 faits, **Q170 non exécuté** (RAM) |
| 33 | Q171 à Q177 | Kyverno, OPA Gatekeeper | Fait |
| 34 | Q178 à Q184 | Sealed Secrets, Vault, External Secrets | Fait |
| 35 | Q185 à Q189 | Trivy Operator, Kubescape, Falco | Fait |

---

# Section 26 : K3s et premiers objets (Q136 à Q143)

## Q136 : installer K3s
K3s est une distribution Kubernetes légère, installée avec le script officiel `get.k3s.io`. La **version est figée** (`v1.37.2+k3s1`) pour que l'installation soit reproductible ; l'installation est ensuite faite par Ansible (section 27). K3s embarque Traefik (Ingress), `local-path` (stockage), metrics-server et un contrôleur NetworkPolicy.

## Q137 : le nœud et les pods système
```bash
kubectl get nodes
kubectl get pods -A
```
![Nœud et pods K3s](docs/captures/q137-k3s-nodes-pods.png)

## Q138 à Q142 : namespace, Deployments, Services
Le namespace `portfolio` (`k8s/00-namespace.yaml`) isole l'application. Trois Deployments (`postgres`, `api`, `frontend`) et trois Services : `postgres` et `api` en `ClusterIP`, `frontend` en `NodePort` (30080).

```bash
kubectl get pods,svc,deploy -n portfolio
```
![Pods, services, deployments](docs/captures/q138-q142-kubectl-get.png)
![Suite : namespace, services, deployments](docs/captures/q138-q142-kubectl-get-suite.png)

**Images locales.** Les images `devsecops-portfolio:1.0` et `devsecops-api:1.0` sont construites avec Docker puis importées dans le containerd de K3s, car K3s n'utilise pas le démon Docker :
```bash
docker save devsecops-api:1.0 | sudo k3s ctr images import -
```
Les Deployments utilisent `imagePullPolicy: Never` et un tag précis (`1.0`, jamais `:latest`).

## Q143 : le frontend joint l'API par le nom du Service
Le frontend lit `API_URL=http://api:4000` : c'est le nom DNS du Service `api`, résolu par le cluster. Le navigateur affiche le badge « Données fournies par l'API Express ».

```bash
kubectl exec -n portfolio deploy/frontend -- wget -qO- http://api:4000/api/health
```
![Frontend vers API](docs/captures/q143-frontend-api.png)
![Site via le NodePort 30080](docs/captures/q143-navigateur-nodeport.png)

### Difficulté : AppArmor bloque PostgreSQL
Sur Ubuntu 26.04 (noyau 7.0), le profil AppArmor par défaut de containerd bloquait les signaux du conteneur PostgreSQL (`DENIED` dans `dmesg`) : le processus tournait en boucle ou échouait avec `permission denied` sur `pg_ctl`. Contournement : `appArmorProfile: Unconfined` sur le pod PostgreSQL, avec un utilisateur non-root (uid 70). C'est un compromis documenté : il empêche ce pod de respecter le niveau Pod Security *baseline* (voir section 31).

---

# Section 27 : Ansible, Vagrant et reconstruction (Q144 à Q146)

## Q144 : un rôle Ansible pour K3s
Le playbook `ansible/k3s/site.yml` prépare la VM avec trois rôles : `ssh` (serveur SSH durci, pas de connexion root), `docker` (Docker, Compose, Buildx) et `k3s` (installation à version figée, attente que le nœud soit `Ready`). Le rôle accepte `k3s_state: present` ou `absent` (désinstallation complète).

```bash
cd ansible/k3s
~/ansible-venv/bin/ansible-playbook -i inventory-local.ini site.yml -e docker_user=$USER -K
```
Résultat : `ok=14 changed=3 failed=0`, nœud `v1.37.2+k3s1`.

![Playbook Ansible K3s](docs/captures/q144-ansible-k3s-role.png)
![Nœud Ready](docs/captures/q144-kubectl-get-nodes.png)

## Q145 : Vagrant (non exécuté)
Le `Vagrantfile` est écrit (`vagrant/k3s/Vagrantfile`) : boîte `bento/ubuntu-24.04`, 2048 Mo, IP privée `192.168.56.50`, dossier `ansible/k3s` monté dans `/ansible`, puis le même `site.yml` lancé par le provisionneur `ansible_local`.

```mermaid
flowchart LR
  V[vagrant up] --> VM[VM Ubuntu 24.04]
  VM --> AL[ansible_local<br/>site.yml]
  AL --> S[SSH durci]
  AL --> D[Docker]
  AL --> K[K3s]
```

**Limite :** `vagrant up` n'a pas pu être exécuté. Notre VM est elle-même une machine VMware, et la virtualisation imbriquée (VT-x) n'est pas activée : VirtualBox refuse de démarrer une VM (`VT-x is not available`). Le fichier et le schéma sont fournis, mais **aucune capture de démarrage n'est présentée**, pour ne pas en inventer. Pour l'exécuter : éteindre la VM, activer « Virtualize Intel VT-x/EPT » dans les paramètres VMware, puis lancer `vagrant up`.

## Q146 : reconstruire le cluster en une commande
`automation/k8s-rebuild.sh` détruit puis recrée tout : désinstallation de K3s, installation (Ansible), import des images, création du Secret, `kubectl apply -f k8s`, attente des Deployments et test du NodePort. Le mot de passe sudo est lu au clavier et passé par variable d'environnement, jamais écrit dans un fichier.

```bash
time ./automation/k8s-rebuild.sh
```
Résultat mesuré : **cluster recréé et portfolio redéployé en 161 secondes**.

![Avant la reconstruction](docs/captures/q146-avant-rebuild.png)
![Reconstruction complète](docs/captures/q146-k8s-rebuild-sortie.png)

---

# Section 28 : ConfigMap, Secret, PVC et Ingress (Q147 à Q152)

## Q147 : ConfigMap
`k8s/05-configmap.yaml` (`portfolio-config`) regroupe la configuration non secrète : `API_URL`, `PORT`, `CORS_ORIGIN`, `POSTGRES_HOST`, `POSTGRES_USER`, `POSTGRES_DB`. Les pods la lisent avec `configMapKeyRef`.

## Q148 : Secret
Le mot de passe de la base n'est **jamais dans Git**. `k8s/create-secret.sh` génère un mot de passe aléatoire, crée le Secret `portfolio-secret` et ne l'affiche pas (le script est idempotent). L'API construit `DATABASE_URL` à partir de variables avec la syntaxe `$(VAR)`.

```bash
./k8s/create-secret.sh
kubectl get secret portfolio-secret -n portfolio
```
![Secret créé](docs/captures/q148-secret.png)

## Déploiement avec ces objets (Q147 à Q151)
PostgreSQL, l'API et le frontend lisent la ConfigMap et le Secret. L'API lance `prisma migrate deploy` au démarrage, donc elle redémarre tant que la base n'est pas prête (visible dans `RESTARTS`).

```bash
kubectl apply -f k8s
```
![Déploiement complet](docs/captures/q147-q151-deploiement-k8s.png)

## Q150 : volume persistant (PVC)
`postgres-data` (1 Gi, classe `local-path`) est monté dans `/var/lib/postgresql/data`, avec `PGDATA` dans un sous-dossier. La stratégie du Deployment est `Recreate`, car un seul pod peut utiliser le volume. **Preuve de persistance :** une ligne « Test PVC » insérée en base survit à la suppression du pod.

![Persistance des données](docs/captures/q150-persistance.png)

## Q152 : Ingress
Traefik (inclus dans K3s) publie le site sous `portfolio.local` : `/api/contact` vers le frontend (route Next.js), `/api` vers l'API, `/` vers le frontend. Sur le poste Windows, une ligne dans le fichier `hosts` associe `portfolio.local` à `192.168.190.141`. Le pare-feu autorise les ports 80 et 443.

```bash
curl -s -o /dev/null -w "frontend : %{http_code}\n" -H "Host: portfolio.local" http://localhost/
curl -s -H "Host: portfolio.local" http://localhost/api/health
```
![PVC et test Ingress](docs/captures/q152-curl-ingress.png)
![Test Ingress, après quelques minutes](docs/captures/q152-curl-ingress-2.png)
![Site via portfolio.local](docs/captures/q152-portfolio-local.png)
![API via portfolio.local](docs/captures/q152-portfolio-local-api.png)

---

# Section 29 : HTTPS avec cert-manager (Q153 à Q155)

## Q153 : installer cert-manager
Helm est installé avec le script officiel (somme de contrôle vérifiée), puis cert-manager `v1.21.3` avec ses CRD.
```bash
helm repo add jetstack https://charts.jetstack.io
helm install cert-manager jetstack/cert-manager --namespace cert-manager --create-namespace --set crds.enabled=true
```
![Installation Helm](docs/captures/q153-helm-install-cert-manager.png)
![Trois pods cert-manager](docs/captures/q153-cert-manager.png)

## Q154 : une autorité de certification locale
`k8s/60-tls.yaml` construit une chaîne : un `Issuer` auto-signé crée un certificat d'autorité (`portfolio-ca`), un second `Issuer` s'appuie sur cette autorité, et il signe le certificat du site (`portfolio-tls`, `portfolio.local`, durée 2160 h, renouvellement 360 h avant l'échéance).

```bash
kubectl get certificate -n portfolio
```
![Issuers et Certificates](docs/captures/q154-issuer-certificate.png)

## Q155 : l'Ingress passe en HTTPS
`k8s/50-ingress.yaml` contient deux Ingress : `portfolio` (entrée `websecure`, secret TLS `portfolio-tls`) et `portfolio-http`, qui redirige le port 80 vers HTTPS grâce à un `Middleware` Traefik. Pour que Chrome fasse confiance au certificat, l'autorité locale est importée dans le magasin utilisateur de Windows (`certutil -user -addstore Root`).

```bash
curl -sk -o /dev/null -w "HTTPS : %{http_code}\n" --resolve portfolio.local:443:127.0.0.1 https://portfolio.local/
curl -s -o /dev/null -w "HTTP  : %{http_code} -> %{redirect_url}\n" -H "Host: portfolio.local" http://localhost/
```
Résultat : `HTTPS : 200` et `HTTP : 301 -> https://portfolio.local/`.

![Redirection HTTP vers HTTPS](docs/captures/q155-https-redirect.png)
![Certificats et Ingress](docs/captures/q155-get-certificate.png)
![Site en HTTPS dans le navigateur, sans avertissement](docs/captures/q155-https-navigateur.png)

---

# Section 30 : ressources, sondes et HPA (Q156 à Q160)

## Requests et limits
Chaque conteneur déclare ses ressources : requêtes `100m` CPU et `128Mi`, limites `500m` CPU et `256Mi` (API) ou `384Mi` (frontend, PostgreSQL). Les requêtes servent au placement et au calcul du HPA, les limites protègent la VM.

## Q158 : sondes de santé
L'API déclare trois sondes sur `/api/health:4000` : **startup** (période 2 s, 30 échecs permis, donc 60 s pour démarrer), **readiness** (10 s) et **liveness** (20 s). La sonde de démarrage empêche Kubernetes de tuer l'API pendant `prisma migrate deploy`. Le message `Startup probe failed … connection refused` visible dans la capture est normal au démarrage.

```bash
kubectl describe pod -n portfolio -l app=api | grep -E 'Liveness|Readiness|Startup|Limits|Requests|cpu|memory'
```
![Sondes et ressources](docs/captures/q158-describe-pod.png)

## Q160 : autoscaling horizontal (HPA)
`k8s/60-hpa.yaml` : HPA `autoscaling/v2` sur le Deployment `api`, entre **1 et 3 réplicas**, cible **70 % de CPU** (mesuré par metrics-server, inclus dans K3s).

```bash
kubectl get hpa -n portfolio
```
![HPA](docs/captures/q160-get-hpa.png)

Lors d'un test de charge, l'API est montée à 3 réplicas puis redescendue. *(Capture de la montée à 3 réplicas : à compléter.)*

---

# Section 31 : RBAC, securityContext et Pod Security Standards (Q161 à Q166)

## Q161 à Q163 : RBAC minimal
`k8s/70-rbac.yaml` crée un `ServiceAccount` `portfolio-app` (avec `automountServiceAccountToken: false`), un `Role` `portfolio-config-reader` qui n'autorise que `get` sur le ConfigMap `portfolio-config`, et le `RoleBinding` correspondant.

```bash
kubectl get sa,role,rolebinding -n portfolio
```
![Objets RBAC](docs/captures/q161-q163-rbac-objets.png)

## Q164 : vérifier avec `kubectl auth can-i`
```bash
SA=system:serviceaccount:portfolio:portfolio-app
kubectl auth can-i get configmaps/portfolio-config -n portfolio --as=$SA   # yes
kubectl auth can-i list configmaps -n portfolio --as=$SA                    # no
kubectl auth can-i get secrets -n portfolio --as=$SA                        # no
kubectl auth can-i delete pods -n portfolio --as=$SA                        # no
```
Seule la lecture du ConfigMap voulu est permise ; lister les ConfigMaps ou les Secrets, supprimer des pods, créer des Deployments ou agir dans un autre namespace est refusé.

![can-i](docs/captures/q164-auth-can-i.png)

## Q165 : securityContext
Frontend et API tournent en **non-root** (`runAsNonRoot`, uid 100 / gid 101 pour le frontend, uid 1000 pour l'API), avec `allowPrivilegeEscalation: false`, `capabilities.drop: [ALL]` et `seccompProfile: RuntimeDefault`. La capture prouve l'uid réel dans les pods.

![securityContext](docs/captures/q165-securitycontext.png)

## Q166 : Pod Security Standards
Le namespace `portfolio` porte les labels `pod-security.kubernetes.io/warn=restricted` et `audit=restricted` : le niveau restricted **avertit et journalise**, sans refuser. Ce choix est volontaire : PostgreSQL doit rester en `appArmorProfile: Unconfined` (voir Q143), ce qui est incompatible avec *baseline* en mode `enforce`.

La démonstration de refus se fait dans deux namespaces temporaires :

| Test | Namespace | Pod | Résultat |
|---|---|---|---|
| A | `pss-baseline` (enforce baseline) | pod privilégié | **refusé** |
| B | `pss-restricted` (enforce restricted) | pod standard (root) | **refusé** |
| C | `pss-baseline` | le même pod standard | accepté |
| D | `pss-restricted` | pod conforme | accepté |

![Labels du namespace](docs/captures/q166-labels-namespace.png)
![Pod refusé en restricted](docs/captures/q166-pod-refuse-restricted.png)
![Tests A à D](docs/captures/q166-pss-tests-a-d.png)

---

# Section 32 : NetworkPolicies (Q167 à Q170)

## Q167 et Q168 : tout interdire, puis ouvrir au strict nécessaire
`k8s/80-networkpolicies.yaml` applique une stratégie *deny by default* :
- `default-deny-all` : aucun trafic entrant ni sortant ;
- `allow-dns` : sortie vers le DNS du cluster ;
- `frontend` : entrée depuis Traefik, sortie vers l'API ;
- `api` : entrée depuis le frontend et Traefik, sortie vers PostgreSQL ;
- `postgres` : entrée uniquement depuis l'API.

```bash
kubectl get networkpolicy -n portfolio
```
![NetworkPolicies](docs/captures/q167-q168-networkpolicies.png)

## Q169 : tests
Un pod « intrus » (`intruder`) essaie de joindre PostgreSQL. **Avant** les politiques, il y arrive ; **après**, la connexion est refusée. Le trafic légitime continue : frontend vers API réussit, **frontend vers PostgreSQL est bloqué**, et le site répond toujours `200` en HTTPS.

![Avant les politiques : l'intrus passe](docs/captures/q169-avant.png)
![Après : l'intrus est bloqué](docs/captures/q169-intrus-bloque.png)
![Flux autorisés](docs/captures/q169-flux-autorises.png)

## Q170 : Cilium et Hubble (non exécuté)
Cilium remplace le CNI du cluster (K3s doit être installé avec `--flannel-backend=none` et sans contrôleur NetworkPolicy interne), ce qui impose de recréer un cluster. Sur cette VM (5,3 Go de RAM, déjà occupés par K3s, Kyverno et les autres composants), un second cluster avec Cilium, Hubble et son interface n'est pas réaliste. **Cette question n'est donc pas réalisée** ; les NetworkPolicies de Q167 à Q169 sont des NetworkPolicies Kubernetes standard, portables vers Cilium. Pour la faire : cluster `kind` ou `k3d` séparé, `cilium install`, `cilium hubble enable --ui`, puis `hubble observe`.

---

# Section 33 : Policy as Code, Kyverno et Gatekeeper (Q171 à Q177)

## Q171 : installer Kyverno
```bash
helm repo add kyverno https://kyverno.github.io/kyverno/
helm install kyverno kyverno/kyverno -n kyverno --create-namespace
kubectl get pods -n kyverno
```
Kyverno 1.20 (chart 3.10.0) : quatre pods en `Running`.

![Kyverno](docs/captures/q171-kyverno.png)

## Q172 à Q175 : quatre politiques
`k8s/policies/kyverno-policies.yaml` (hors du dossier appliqué par `kubectl apply -f k8s`, pour ne pas les mélanger au déploiement) contient quatre `ValidatingPolicy`, actives sur le namespace `portfolio`, pour les Pods **et** les Deployments :

| Politique | Règle |
|---|---|
| `disallow-latest-tag` | l'image doit avoir un tag précis, pas `:latest` |
| `disallow-privileged` | pas de conteneur privilégié |
| `require-run-as-nonroot` | `runAsNonRoot: true` obligatoire |
| `require-requests-limits` | requests et limits CPU/mémoire obligatoires |

```bash
kubectl get validatingpolicies
```
![ValidatingPolicies prêtes](docs/captures/q172-q175-validatingpolicy.png)

### Difficulté : Kyverno 1.20 n'accepte plus `ClusterPolicy`
Les `ClusterPolicy` classiques (`kyverno.io/v1`) ont été **supprimées dans Kyverno 1.20**. Elles sont refusées à l'application. Les politiques ont été réécrites avec le nouveau type `ValidatingPolicy` (`policies.kyverno.io/v1`), qui s'écrit en **CEL** (Common Expression Language) avec `matchConstraints` et `validationActions: [Deny]`.

## Q176 : refus et acceptation
Un Deployment volontairement non conforme (`nginx:latest`, privilégié, sans limites) est **refusé avec les quatre messages**. Le PodSecurity du namespace ajoute son propre avertissement `restricted:latest`, ce qui montre que les deux mécanismes se complètent. Les vrais Deployments (`kubectl apply` de `10`, `20`, `30`) restent acceptés (`unchanged`) et ne sont pas touchés.

![Refus par Kyverno](docs/captures/q176-refus-kyverno.png)
![Les Deployments conformes sont acceptés](docs/captures/q176-conformes-acceptes.png)

## Q177 : OPA Gatekeeper, et comparaison avec Kyverno
La règle « pas de `:latest` » est réécrite avec Gatekeeper dans un namespace séparé, `gk-demo`, pour ne pas chevaucher Kyverno. Gatekeeper v3.23.1 est installé avec Helm (`replicas=1`, `audit.replicas=1`).

```bash
helm repo add gatekeeper https://open-policy-agent.github.io/gatekeeper/charts
helm install gatekeeper gatekeeper/gatekeeper -n gatekeeper-system --create-namespace --set replicas=1 --set audit.replicas=1
```
![Gatekeeper en marche](docs/captures/q177-gatekeeper.png)

La règle s'écrit en deux objets. Le `ConstraintTemplate` contient la logique en **Rego** (`k8s/policies/gatekeeper-template.yaml`) :
```rego
package k8sdisallowlatesttag

violation[{"msg": msg}] {
  c := input.review.object.spec.containers[_]
  endswith(c.image, ":latest")
  msg := sprintf("conteneur %v : l'image %v utilise :latest", [c.name, c.image])
}

violation[{"msg": msg}] {
  c := input.review.object.spec.containers[_]
  parts := split(c.image, "/")
  last := parts[count(parts) - 1]
  not contains(last, ":")
  not contains(last, "@")
  msg := sprintf("conteneur %v : l'image %v n'a pas de tag (latest implicite)", [c.name, c.image])
}
```
La `Constraint` (`k8s/policies/gatekeeper-constraint.yaml`) l'applique : `kind: K8sDisallowLatestTag`, `enforcementAction: deny`, pods du namespace `gk-demo`.

![ConstraintTemplate et Constraint](docs/captures/q177-constrainttemplate.png)

Tests : `nginx:latest` est **refusé**, `nginx` sans tag est **refusé**, `nginx:1.27` est **accepté**.

![Refus et acceptation par Gatekeeper](docs/captures/q177-gatekeeper-refus.png)

### Difficultés
- **Image bloquée** : le téléchargement de `openpolicyagent/gatekeeper-crds` depuis containerd restait en `ContainerCreating` pendant plus de 7 minutes. Solution : `docker pull`, puis `docker save | sudo k3s ctr images import -`, comme pour les images de l'application.
- **`import rego.v1` refusé** : Gatekeeper répond `invalid import: bad import: "rego.v1"`. Le champ `rego:` d'un `ConstraintTemplate` n'accepte que la syntaxe Rego classique (`violation[{"msg": msg}] { ... }`).

### Kyverno ou Gatekeeper ?

| Critère | Kyverno 1.20 | OPA Gatekeeper 3.23 |
|---|---|---|
| Langage | CEL dans un YAML natif Kubernetes | Rego, langage dédié à apprendre |
| Objets | une seule politique | `ConstraintTemplate` + `Constraint` |
| Courbe d'apprentissage | faible si on connaît Kubernetes | plus raide |
| Installation sur ce lab | directe | image à importer à la main |
| Audit des objets existants | rapports de politique | pod `audit` intégré |
| Points forts | simplicité, mutation, génération | écosystème OPA, politiques très expressives et réutilisables |

---

# Section 34 : gérer les secrets (Q178 à Q184)

Trois approches, du plus simple au plus complet.

## Q178 : le problème
Un `Secret` Kubernetes n'est qu'encodé en **base64**, pas chiffré : il se décode sans clé. Il ne peut donc pas être commité dans Git.

```bash
kubectl create secret generic demo-secret -n sealed-demo --from-literal=password='valeur-demo-1' --dry-run=client -o yaml
grep password demo-secret.yaml | awk '{print $2}' | base64 -d     # valeur-demo-1
```
![Un Secret se décode sans clé](docs/captures/q178-secret-base64.png)

## Q179 : Sealed Secrets, chiffrer pour Git
Le contrôleur Sealed Secrets (chart 2.22.0, application 0.41.2) détient une clé privée dans le cluster. L'outil `kubeseal` chiffre un Secret avec la clé publique et produit un `SealedSecret`, **qu'on peut mettre dans Git** : seul le cluster sait le déchiffrer.

```bash
helm repo add sealed-secrets https://bitnami.github.io/sealed-secrets
helm install sealed-secrets sealed-secrets/sealed-secrets -n sealed-secrets --create-namespace --set-string fullnameOverride=sealed-secrets-controller
kubeseal --controller-name sealed-secrets-controller --controller-namespace sealed-secrets --format yaml < demo-secret.yaml > k8s/sealed/demo-sealedsecret.yaml
```
![Contrôleur Sealed Secrets](docs/captures/q179-sealed-secrets-controller.png)
![SealedSecret chiffré](docs/captures/q179-sealedsecret-yaml.png)

*Difficulté :* l'adresse du dépôt Helm a changé (`bitnami-labs.github.io` répondait 404 ; le projet est maintenant sous `bitnami.github.io/sealed-secrets`). L'image du contrôleur et l'outil `kubeseal` v0.41.2 ont aussi été téléchargés à part.

## Q180 : le contrôleur recrée le Secret
```bash
kubectl apply -f k8s/sealed/demo-sealedsecret.yaml
kubectl get sealedsecret,secret -n sealed-demo
```
Le `Secret` `demo-secret` est créé automatiquement et contient `valeur-demo-1`.

![Secret recréé](docs/captures/q180-secret-recree.png)

## Q181 : rotation
On change la valeur, on la re-scelle, on réapplique : le texte chiffré change (`AgBJOU…` devient `AgB4TY…`) et le Secret du cluster est mis à jour (`valeur-demo-2-rotation`). Un pod qui utilise ce secret doit ensuite être redémarré (`kubectl rollout restart`).

![Rotation](docs/captures/q181-rotation.png)

## Q182 : Vault
Vault 2.0.4 est installé en **mode dev** (un seul pod, sans stockage persistant, `injector` désactivé), uniquement pour la démonstration. Le jeton `root` du mode dev n'est valable qu'ici : en production, on utilise l'authentification Kubernetes et un Vault durci.

```bash
helm install vault hashicorp/vault -n vault --create-namespace --set server.dev.enabled=true --set server.dev.devRootToken=root --set injector.enabled=false
```
![Vault](docs/captures/q182-vault.png)

## Q183 : stocker un secret dans Vault
```bash
vault kv put secret/portfolio/db password=valeur-vault-1
vault kv get secret/portfolio/db
```
![Secret dans Vault](docs/captures/q183-vault-kv.png)

## Q184 : External Secrets Operator
ESO (image `external-secrets:v2.15.0`) lit le secret dans Vault et crée le `Secret` Kubernetes. Deux objets (`k8s/vault/`) : un `SecretStore` (où est Vault, quel jeton) et un `ExternalSecret` (quel secret recopier, `refreshInterval: 15s`). Le jeton démo est créé à la main dans le namespace, jamais dans Git.

```bash
kubectl get secretstore,externalsecret -n eso-demo
kubectl get secret db-secret -n eso-demo -o jsonpath='{.data.password}' | base64 -d     # valeur-vault-1
```
![ESO installé](docs/captures/q184-eso.png)
![ExternalSecret synchronisé](docs/captures/q184-externalsecret.png)

**Rotation côté Vault** : on change la valeur dans Vault ; sans aucune commande Kubernetes, ESO met `db-secret` à jour au cycle suivant (`valeur-vault-2-rotation`).

![Rotation depuis Vault](docs/captures/q184-rotation-vault.png)

### Sealed Secrets ou Vault + ESO ?

| Critère | Sealed Secrets | Vault + ESO |
|---|---|---|
| Où est le secret | chiffré **dans Git** | dans **Vault**, hors Git |
| Source de vérité | le dépôt Git | le coffre Vault |
| Rotation | re-sceller et commiter | changer la valeur dans Vault, ESO resynchronise |
| Complexité et RAM | légère (1 pod) | Vault + 3 pods ESO |
| Audit et droits | limités | fins (politiques, journal d'audit) |
| Idéal pour | GitOps simple, petite équipe | secrets partagés, entreprise |

---

# Section 35 : analyser et surveiller (Q185 à Q189)

## Q185 et Q186 : Trivy Operator
Trivy Operator (chart 0.38.1, application 0.36.1, scanner Trivy 0.76.1) scanne en continu ce qui tourne dans le cluster : vulnérabilités des images, audit des manifests, droits RBAC. Il est limité aux namespaces `portfolio` (puis `trivy-demo`) avec un seul scan à la fois, pour ménager la RAM.

```bash
helm install trivy-operator aqua/trivy-operator -n trivy-system --create-namespace --set targetNamespaces=portfolio --set operator.scanJobsConcurrentLimit=1
kubectl get vulnerabilityreports -A -o wide
kubectl get configauditreports -A
kubectl get rbacassessmentreports -n portfolio
```
![Trivy Operator](docs/captures/q185-trivy-operator.png)

**Rapports d'audit** : 14 `configauditreports` sur `portfolio` (Ingress, NetworkPolicies, PVC, ReplicaSets, Services), un sur `trivy-demo`, et un rapport RBAC pour le Role `portfolio-config-reader`.

![Rapports d'audit de configuration](docs/captures/q186-configauditreports.png)

**Rapport de vulnérabilités** : `postgres:16-alpine` compte **1 CRITICAL, 8 HIGH, 4 MEDIUM, 0 LOW** et 75 UNKNOWN. Les CRITICAL et HIGH sont à traiter en priorité (version corrigée de l'image) ; UNKNOWN désigne des failles sans gravité attribuée.

![Rapport de vulnérabilités](docs/captures/q186-vulnerabilityreports.png)

**Limite :** les images `devsecops-portfolio:1.0` et `devsecops-api:1.0` ne sont **pas scannables par l'opérateur** : elles n'existent que dans le containerd local (`imagePullPolicy: Never`), le job de scan n'a pas accès à ce socket et Docker Hub répond `UNAUTHORIZED`. Elles sont déjà scannées par Trivy dans la CI (sections précédentes).

![Images locales introuvables](docs/captures/q186-limite-images-locales.png)

Les rapports sont conservés dans `docs/trivy-operator-rapports.txt`. Chaque job de scan retélécharge la base de vulnérabilités (133 Mo, environ 2 minutes), ce qui explique l'attente avant l'apparition des rapports.

## Q187 : Kubescape
Kubescape v4.0.20 (installé par le script officiel, somme de contrôle vérifiée) évalue le namespace `portfolio` avec le framework **NSA/CISA**.

```bash
kubescape scan framework nsa --include-namespaces portfolio
```
**Avant :** score de conformité **73,11 %**, 4 ressources en échec sur 29, six contrôles en échec.

![Kubescape, avant](docs/captures/q187-kubescape-nsa.png)

Trois échecs venaient de PostgreSQL et ont été corrigés dans `k8s/10-postgres.yaml` : `allowPrivilegeEscalation: false` et `capabilities.drop: [ALL]` (contrôles *Allow privilege escalation* et *Linux hardening*), `seccompProfile: RuntimeDefault`, et `automountServiceAccountToken: false` (contrôle *Automatic mapping of service account*). PostgreSQL redémarre normalement avec ces restrictions, et le site répond toujours.

**Après :** score **76,44 %**.

![Kubescape, après](docs/captures/q187-kubescape-apres.png)

Échecs restants, **volontairement non corrigés** :

| Contrôle | Raison |
|---|---|
| *Administrative Roles* et *Prevent containers from allowing command execution* | faux positifs : la ressource en cause est le groupe intégré `system:masters` de K3s, pas un Role du projet |
| *Immutable container filesystem* (3/3) | PostgreSQL, Next.js et Express ont besoin d'écrire (données, cache, `/tmp`) ; un système de fichiers en lecture seule risquerait de casser des pods qui fonctionnent. Risque accepté |

La couverture du scan est de 83 % (24 contrôles sur 26) : `C-0069` et `C-0070` exigent l'opérateur Kubescape, et les contrôles `ClusterDescribe` concernent les clouds GKE, EKS et AKS, pas K3s.

## Q188 et Q189 : Falco
Falco 0.45.2 (chart 9.2.2) surveille les appels système des conteneurs avec le pilote **modern eBPF**, sans compilation de module noyau. Les règles sont téléchargées au démarrage par `falcoctl`.

```bash
helm install falco falcosecurity/falco -n falco --create-namespace --set driver.kind=modern_ebpf --set tty=true \
  --set resources.requests.memory=256Mi --set resources.limits.memory=768Mi
```
*(Capture de l'état des pods Falco, `2/2 Running` : à compléter.)*

**Faux positif observé :** dès le démarrage, Falco signale `Redirect stdout/stdin to network connection` pour le script de healthcheck du conteneur Docker Floci (`container_name=devsecops-floci`). La règle est correcte, mais le comportement est légitime : c'est un exemple de réglage de règle à prévoir (exception pour ce conteneur).

**Attaque simulée (Q189).** Un intrus ouvre un shell dans le pod frontend :
```bash
kubectl exec -it deploy/frontend -n portfolio -- sh
cat /etc/shadow     # Permission denied : le pod est non-root
```
Falco détecte l'ouverture du shell, avec l'utilisateur `nextjs` (uid 100), le conteneur `frontend`, le pod `frontend-8886b9fd-86x92` et le namespace `portfolio` :
```
Notice A shell was spawned in a container with an attached terminal | user=nextjs user_uid=100
  process=sh container_name=frontend k8s_pod_name=frontend-8886b9fd-86x92 k8s_ns_name=portfolio
```
Le refus de `cat /etc/shadow` montre aussi l'effet du `securityContext` de la section 31.

![Alerte Falco](docs/captures/q189-falco-alerte.png)

L'alerte est conservée dans `docs/falco-alertes.txt`.

---

# Difficultés rencontrées sur l'activité 7

| Problème | Cause | Solution |
|---|---|---|
| PostgreSQL en boucle ou `permission denied` sur `pg_ctl` | profil AppArmor de containerd (Ubuntu 26.04, noyau 7.0) bloque les signaux | `appArmorProfile: Unconfined` et uid 70 non-root, documenté comme compromis |
| `x509: certificate signed by unknown authority` après recréation du cluster | l'ancien kubeconfig référence l'ancienne autorité | recopier le nouveau kubeconfig |
| `vagrant up` impossible | VT-x indisponible dans la VM VMware | Q145 documenté sans exécution |
| Kyverno refuse `ClusterPolicy` | type supprimé dans Kyverno 1.20 | réécriture en `ValidatingPolicy` (CEL) |
| Gatekeeper reste en `ContainerCreating` | pull de l'image trop lent depuis containerd | `docker pull`, puis import dans K3s |
| `ConstraintTemplate` refusé | `import rego.v1` non accepté | syntaxe Rego classique |
| `helm repo add sealed-secrets` répond 404 | le dépôt a déménagé de `bitnami-labs` vers `bitnami` | nouvelle URL |
| Trivy Operator : pas de rapport pour nos images | images locales introuvables par le job de scan | scan d'images publiques, limite documentée |
| Collage de commandes multi-lignes qui vide un fichier | une ligne commençant par `\|` est rejetée, la redirection `>` s'exécute seule | restaurer le fichier, une commande par ligne |

# Captures à compléter

Ces captures n'ont pas pu être prises ou n'existent pas : elles sont signalées dans le texte, rien n'a été inventé.

- Q145 : démarrage de la VM Vagrant (VT-x indisponible).
- Q160 : montée de l'API à 3 réplicas sous charge.
- Q170 : Cilium et Hubble (RAM insuffisante).
- Q188 : pods Falco en `2/2 Running`.

---

# Activité 8 : Helm, Kustomize, Harbor et GitOps (sections 36 à 46, Q190 à Q242)

Cette activité industrialise le déploiement du portfolio : paquets **Helm** et surcouches **Kustomize**, images publiées dans un registre privé **Harbor** et contrôlées avant déploiement, puis GitOps avec Argo CD et Jenkins, et supervision avec Prometheus et Grafana. **Cette première partie couvre les sections 36 à 42 et 45** ; les sections 43, 44 et 46 (traces, journaux, tests ZAP et k6) suivent dans une seconde pull request. Tout tourne sur le même cluster K3s que l'activité 7 (VM `automatisation`, `192.168.190.141`).

```mermaid
flowchart LR
  D[docker push] --> H[(Harbor<br/>projet portfolio)]
  C[cosign sign<br/>clé privée] -->|signature| H
  H -->|imagePullSecret robot<br/>lecture seule| K[K3s]
  K -->|admission| V{Kyverno<br/>verifyImages}
  V -->|signature valide| OK[Pod créé]
  V -->|signature absente| KO[Refusé]
```

---

# Section 36 : Helm (Q190 à Q195)

## Q190 : installer Helm
Helm 3.22.1 était déjà installé sur la VM (`helm version`). Il sert à empaqueter le portfolio en un **chart** paramétrable.

## Q191 : le chart du frontend et de l'API
Le chart est dans `helm/portfolio/` (créé avec `helm create`, puis nettoyé de ses exemples) :

```
helm/portfolio/
├── Chart.yaml
├── values.yaml
└── templates/
    ├── serviceaccount.yaml
    ├── configmap.yaml
    ├── frontend.yaml      (Deployment + Service)
    ├── api.yaml           (Deployment + Service)
    ├── postgres.yaml      (PVC + Deployment + Service, optionnel)
    └── ingress.yaml
```

Choix de conception :
- Le chart est installé dans un **namespace séparé** (`portfolio-helm`, hôte `helm.portfolio.local`), car Helm refuse de gérer des objets créés par `kubectl apply` (`frontend`, `api` existent déjà dans `portfolio`). Le déploiement de l'activité 7 reste intact.
- PostgreSQL est dans le chart mais **optionnel** (`postgres.enabled`), pour que l'API démarre sans dépendre d'un autre namespace.
- Le **mot de passe de la base n'est jamais dans le chart ni dans Git** : le secret `portfolio-secret` est copié à la main dans le namespace avec `kubectl`, sans être affiché.
- Les `securityContext` de l'activité 7 sont conservés (non-root, `drop ALL`, `seccompProfile`).

## Q192 : `values.yaml`
Valeurs configurables : image et tag du frontend et de l'API, nombre de réplicas, ressources (`requests` et `limits`), configuration (`API_URL`, `CORS_ORIGIN`, base de données), nom du secret, Postgres et Ingress (classe, hôte).

```yaml
frontend:
  image: {repository: devsecops-portfolio, tag: "1.0", pullPolicy: Never}
  replicas: 1
api:
  image: {repository: devsecops-api, tag: "1.0", pullPolicy: Never}
  replicas: 1
ingress:
  enabled: true
  className: traefik
  host: helm.portfolio.local
```

## Q193 : `helm install` et `helm upgrade`
```bash
helm lint helm/portfolio
helm install portfolio helm/portfolio -n portfolio-helm
helm upgrade portfolio helm/portfolio -n portfolio-helm --set frontend.replicas=2 --set api.replicas=2
```
![helm lint et structure du chart](docs/captures/activite8/helm-lint-structure.png)
![Installation : pods et release](docs/captures/activite8/helm-install-pods.png)

`helm lint` répond `1 chart(s) linted, 0 chart(s) failed` (seul message : une icône est recommandée dans `Chart.yaml`).

*Difficulté :* après la première installation, PostgreSQL redémarrait en boucle et l'API échouait (`P1001: Can't reach database server`). Mon template avait **oublié la variable `PGDATA`** présente dans `k8s/10-postgres.yaml` : sans elle, Postgres initialise la base à la racine du volume, qui contient `lost+found`. Le correctif (révision 2) a été appliqué par `helm upgrade`, ce qui a aussi servi de premier essai de mise à jour.

## Q194 : `helm rollback`
```bash
helm rollback portfolio 2 -n portfolio-helm
helm history portfolio -n portfolio-helm
```

| Révision | État | Description |
|---|---|---|
| 1 | superseded | Install complete |
| 2 | superseded | Upgrade complete (ajout de `PGDATA`) |
| 3 | superseded | Upgrade complete (2 réplicas frontend et API) |
| 4 | deployed | Rollback to 2 |

Le retour à la révision 2 a ramené l'API à un seul réplica (un pod passe en `Terminating`).

![helm history et rollback](docs/captures/activite8/helm-rollback-history.png)

## Q195 : ce que contient le dépôt
`helm lint`, la structure du chart, `kubectl get pods`, `helm history` : captures ci-dessus. Les namespaces de démonstration ont été supprimés ensuite (`helm uninstall`) pour libérer la RAM.

---

# Section 37 : Kustomize (Q196 à Q200)

## Q196 : la base
`kustomize/base/` contient les manifests communs, repris de `k8s/` **sans namespace en dur** : ConfigMap, PostgreSQL, Deployments frontend et API, Services, ServiceAccount. Le Service du frontend est en `ClusterIP` (au lieu de `NodePort 30080`) pour que plusieurs environnements ne se disputent pas le même port.

## Q197 et Q198 : les trois environnements
`kustomize/overlays/dev|staging|prod` : chacun fixe son namespace, son nombre de réplicas et corrige la ConfigMap avec un `patch` JSON.

| Environnement | Namespace | Frontend | API | `API_URL` | `CORS_ORIGIN` |
|---|---|---|---|---|---|
| dev | `portfolio-dev` | 1 | 1 | `http://api.portfolio-dev.svc.cluster.local:4000` | `https://dev.portfolio.local` |
| staging | `portfolio-staging` | 2 | 2 | `http://api.portfolio-staging.svc.cluster.local:4000` | `https://staging.portfolio.local` |
| prod | `portfolio-prod` | 3 | 3 | `http://api.portfolio-prod.svc.cluster.local:4000` | `https://prod.portfolio.local` |

```bash
kubectl kustomize kustomize/overlays/prod     # génère le YAML sans rien déployer
```
![Structure et build des trois overlays](docs/captures/activite8/kustomize-structure-build.png)

## Q199 : déployer
```bash
kubectl apply -k kustomize/overlays/dev
kubectl apply -k kustomize/overlays/staging
```
![DEV déployé](docs/captures/activite8/kustomize-apply-dev.png)
![STAGING : 2 frontends, 2 API, 1 Postgres](docs/captures/activite8/kustomize-staging-pods.png)
![Configuration différente par environnement](docs/captures/activite8/kustomize-config-par-env.png)

**PROD a été généré et comparé, mais pas déployé** : trois réplicas de chaque composant en plus de DEV et STAGING dépassent la RAM de la VM (5,3 Go). Les deux autres environnements ont été supprimés après les captures.

## Q200 : Helm ou Kustomize ?

| Critère | Helm | Kustomize |
|---|---|---|
| Principe | **gabarits** (Go templates) + `values.yaml` | **YAML pur** + patchs par environnement |
| Lisibilité | demande de connaître la syntaxe des gabarits | on lit directement du Kubernetes |
| Gestion des versions | historique de releases, `rollback` intégré | pas d'historique (c'est Git qui sert d'historique) |
| Paramétrage | très souple (`--set`, conditions, boucles) | limité aux patchs et aux générateurs |
| Distribution | charts publiables et réutilisables | surcouches locales à un dépôt |
| Piège rencontré ici | oubli de `PGDATA` dans le gabarit | rien à recopier, mais pas de retour arrière |

Dans ce projet, **Kustomize convient pour les différences entre environnements** (peu de valeurs à changer), et **Helm pour packager l'application** avec un historique et un retour arrière.

---

# Section 38 : images Harbor et contrôle avant déploiement (Q201 à Q204)

## Q201 : utiliser les images de Harbor
Harbor 2.14.6 tourne avec `docker compose` dans `~/harbor-install/harbor`, en HTTP sur `192.168.190.141:8085`. Un **projet privé `portfolio`** reçoit les deux images (`devsecops-portfolio` et `devsecops-api`, tag `1.0`), envoyées par `automation/harbor-setup.sh`.

K3s accepte ce registre HTTP grâce à `/etc/rancher/k3s/registries.yaml` :

```yaml
mirrors:
  "192.168.190.141:8085":
    endpoint:
      - "http://192.168.190.141:8085"
```

Les Deployments `k8s/20-frontend-deployment.yaml` et `k8s/30-api-deployment.yaml` utilisent maintenant `192.168.190.141:8085/portfolio/...`, avec `imagePullPolicy: IfNotPresent` et `imagePullSecrets: harbor-pull`.

![Les Deployments passent aux images Harbor, rollout réussi](docs/captures/activite8/portfolio-images-harbor.png)
![Pods et commit : le portfolio répond `HTTP 200` avec les images Harbor](docs/captures/activite8/portfolio-images-harbor-pods.png)

*Les captures de l'interface Harbor et du résultat du script n'ont pas été prises ; les deux captures ci-dessus montrent le résultat côté cluster (images en `192.168.190.141:8085/portfolio/...`).*

## Q202 : compte robot en lecture seule
Le compte robot `robot$portfolio+k3s-pull` n'a que le droit **`pull`** sur le projet `portfolio`. Son secret est enregistré **directement dans Kubernetes** (`kubectl create secret docker-registry harbor-pull`), sans jamais être affiché ni écrit dans Git. Contrôle : une lecture avec le robot répond `HTTP 200`.


## Q203 : signer les images et vérifier avant le déploiement
**Signature.** Cosign v3.1.4 signe chaque image **par son empreinte** (`@sha256:...`) avec une paire de clés dédiée (`~/cosign-keys/harbor/`). La clé **publique** `cosign-harbor.pub` est dans le dépôt ; la clé privée n'y est jamais.

```bash
cosign sign --yes --key ~/cosign-keys/harbor/cosign.key \
  --use-signing-config=false --new-bundle-format=false --tlog-upload=false \
  localhost:8085/portfolio/devsecops-api@sha256:d4159e72...
cosign verify --key cosign-harbor.pub --new-bundle-format=false --insecure-ignore-tlog=true ...
```
Les deux vérifications répondent `The signatures were verified against the specified public key`.

*La vérification de la signature est aussi visible sur la capture `gitops-api-version.png` (section 39) et `gitops-promotion.png` (section 40).*

**Contrôle à l'admission.** Kyverno 1.19.2 (chart 3.9.2, version allégée : un seul contrôleur d'admission) applique la politique `ImageValidatingPolicy` `verifier-images-harbor` (`k8s/policies/kyverno-verify-images.yaml`) :
- elle vérifie la signature avec la clé publique, pour toute image de `192.168.190.141:8085/portfolio/*` ;
- elle lit Harbor avec le secret `harbor-pull` ;
- elle ne s'applique qu'aux namespaces étiquetés `verify-images=enabled` (`verif-signatures` et `portfolio`, puis `portfolio-dev`, `portfolio-staging` et `portfolio-prod` en section 40), pour ne rien bloquer d'autre.


## Q204 : une image non signée est refusée
Une image sans signature (`postgres:16-alpine` republiée sous `non-signe:1.0`) est refusée ; l'image signée est acceptée (résultat complet dans `docs/kyverno-verifyimages-test.txt`).

```
Test 2 : pod avec l'image NON SIGNEE
Error from server: error when creating "STDIN": admission webhook
"ivpol.validate.kyverno.svc-fail-finegrained-verifier-images-harbor" denied the request:
Policy verifier-images-harbor failed: Image refusee : signature Cosign absente ou invalide
```
*Les captures Kyverno n'ont pas été prises : la preuve est le texte de refus ci-dessus et le fichier `docs/kyverno-verifyimages-test.txt`.*

Le redémarrage de l'API dans le namespace `portfolio` (maintenant protégé par la même politique) s'est aussi déroulé normalement, ce qui confirme que la signature est bien validée sur le vrai déploiement.

**Choix à connaître.** La politique ignore la **transparence publique** (`ctlog.insecureIgnoreTlog` et `insecureIgnoreSCT`) : les signatures n'ont pas été inscrites dans le journal public Rekor (`--tlog-upload=false`). La signature est bien vérifiée avec la clé publique, mais sans preuve d'horodatage publique, ce qui est acceptable pour un registre privé de laboratoire.

### Difficultés rencontrées (section 38)

| Problème | Cause | Solution |
|---|---|---|
| Harbor arrêté après redémarrage ; `docker compose up` répond `permission denied` | `common/config/` appartient à `root` | `sudo docker compose up -d` |
| `harbor-core` en boucle (`i/o timeout` vers Redis) | `ufw` (`deny routed`) filtre le trafic entre conteneurs, car `br_netfilter` est actif | `ufw route allow` et `ufw allow in on` limités au pont Harbor |
| L'hôte n'atteint plus Harbor (`HTTP 000`) alors que les conteneurs sont `healthy` | le pont Docker avait perdu son adresse IPv4 (et sa route) | `ip addr add 172.19.0.1/16 dev br-...` (correction temporaire, à refaire après un redémarrage) |
| Mot de passe admin de Harbor perdu | changé depuis l'interface | sel et mot de passe de `admin` vidés dans la base, puis redémarrage de `core` (retour au mot de passe initial) |
| Mot de passe de l'ancienne clé Cosign perdu (`decryption failed`) | clé créée dans une activité précédente | nouvelle paire de clés dédiée à Harbor ; l'ancienne reste intacte |
| `--tlog-upload=false is not supported with --signing-config` | options par défaut de Cosign v3 | ajout de `--use-signing-config=false` et `--new-bundle-format=false` |
| Kyverno : `no matching signatures: offline verification failed` | signature sans inscription Rekor | `ctlog.insecureIgnoreTlog: true` dans la politique |
| Pods `Evicted`, webhooks Kyverno et cert-manager sans point de terminaison | disque à 91 %, seuil d'éviction du kubelet à 15 % de libre | nettoyage Docker, puis seuil abaissé à 5 % dans `/etc/rancher/k3s/config.yaml` (réglage de laboratoire) |
| Pods `ContainerCreating`, `PVC` en `Pending` | images supprimées par `crictl rmi --prune`, provisionneur de volumes bloqué | réimport des images, redémarrage de `local-path-provisioner` |
| Téléchargement lent des images Kyverno | `reg.kyverno.io` lent depuis la VM | pré-téléchargement avec Docker puis import dans K3s |

---

# Section 39 : Argo CD (Q205 à Q210)

```mermaid
flowchart LR
  J[Jenkins<br/>build, scan, SBOM, signature] --> H[(Harbor<br/>image signée)]
  J -->|met à jour le digest| G[branche gitops<br/>overlays dev, staging, prod]
  G -->|surveillée| A[Argo CD]
  A -->|synchronise| K[K3s<br/>portfolio-dev, staging, prod]
  K -->|admission| V{Kyverno<br/>signature}
  H -->|pull| K
```

## Installation
Argo CD est installé avec le chart Helm `argo/argo-cd` **10.18.0** (Argo CD **v3.6.1**) dans le namespace `argocd`, par `automation/argocd-install.sh`. Pour économiser la RAM, Dex et les notifications sont désactivés (`--set dex.enabled=false --set notifications.enabled=false`). L'interface est exposée en `NodePort` : HTTPS sur **30443** (certificat auto-signé, d'où l'avertissement du navigateur) et HTTP sur **30081** (le port 30080 est déjà pris par le frontend). Le mot de passe initial de `admin` se lit dans le secret `argocd-initial-admin-secret` ; il n'est écrit nulle part dans le dépôt.

![Pods Argo CD](docs/captures/activite8/argocd-pods.png)
![Interface Argo CD, avant la première application](docs/captures/activite8/argocd-interface.png)

La capture des pods montre une erreur de téléchargement du chart (`lookup github.com ... i/o timeout`) : le DNS de la VM est instable. Le script a été rendu **tolérant** (nouvelles tentatives sur `curl` et sur `helm pull`), et les pods sont ensuite passés à `Running`.

## La source de vérité : une branche `gitops` dans le même dépôt
Au lieu d'un second dépôt, Argo CD lit une **branche orpheline `gitops`** du dépôt `devsecops-portfolio-next` (créée par `automation/gitops-init.sh`). Elle ne contient que les manifests de déploiement :

```
gitops (branche orpheline)
├── README.md
├── base/                      (manifests communs, images référencées par digest)
└── overlays/
    ├── dev/kustomization.yaml
    ├── staging/kustomization.yaml
    └── prod/kustomization.yaml
```

Les images sont **épinglées par digest** (`images:` de Kustomize avec `digest: sha256:...`) et non par un tag modifiable : ce qui est déployé est exactement ce qui a été signé.

## Application `portfolio-dev` (Q205 à Q207)
`k8s/argocd/application-dev.yaml` déclare une `Application` qui suit `overlays/dev` de la branche `gitops`, avec **synchronisation automatique, `prune` et `selfHeal`**. Elle passe `Synced` et `Healthy` :

![Application portfolio-dev synchronisée](docs/captures/activite8/argocd-dev-synced.png)
![Vue en ligne de commande : pods et images par digest](docs/captures/activite8/argocd-dev-synced-cli.png)

## Changer l'état par Git, pas par `kubectl` (Q208)
Un commit sur la branche `gitops` (`count: 1` devient `count: 2` pour les deux composants) suffit : Argo CD détecte le changement et ajoute un pod frontend et un pod API.

![Commit : dev passe à 2 réplicas](docs/captures/activite8/argocd-replicas-avant.png)
![Résultat : 2 pods API et 2 pods frontend](docs/captures/activite8/argocd-replicas-apres.png)

## Auto-réparation (Q209)
Le frontend est mis à 5 réplicas **à la main** avec `kubectl scale`. Argo CD détecte la dérive par rapport à Git et revient à 2 en environ 40 secondes :

```
--- AVANT sabotage ---                          frontend   2/2
--- juste apres : 5 demandes manuelles ---      frontend   2/5
--- 40 s plus tard : Argo CD a repare ---       frontend   2/2
```
![Auto-réparation](docs/captures/activite8/argocd-self-heal.png)

## Changer de version de l'API par Git (Q210)
`automation/gitops-api-1-1.sh` construit l'API 1.1, la publie dans Harbor, la **signe avec Cosign**, vérifie la signature, puis remplace le digest dans `overlays/dev`. Argo CD déploie la nouvelle empreinte (`d4159e72...` devient `983ad336...`).

![API 1.1 déployée par Git](docs/captures/activite8/gitops-api-version.png)

*Note :* l'image 1.1 est construite **par couche** à partir de l'image 1.0 (`FROM` 1.0 plus une étiquette), pour ne pas dépendre du réseau instable de la VM (téléchargement de paquets). Le contenu de l'application est donc identique à la 1.0 ; seul le digest change, ce qui suffit à démontrer le mécanisme.

---

# Section 40 : environnements GitOps (Q211 à Q215)

## Trois environnements pour une seule définition
Une `ApplicationSet` (`k8s/argocd/applicationset.yaml`, générateur par liste) crée automatiquement `portfolio-dev`, `portfolio-staging` et `portfolio-prod`, chacune pointant vers son overlay de la branche `gitops`. Elle a remplacé l'application créée à la main (`portfolio-dev`). Les namespaces reçoivent l'étiquette `verify-images=enabled`, donc **la politique Kyverno de signature s'applique aussi à ces trois environnements**.

| Environnement | Namespace | Frontend | API | Source |
|---|---|---|---|---|
| dev | `portfolio-dev` | 1 | 1 | `overlays/dev` |
| staging | `portfolio-staging` | 1 | 1 | `overlays/staging` |
| prod | `portfolio-prod` | 2 | 2 | `overlays/prod` |

Les réplicas sont plus bas que dans la section 37 (staging 2, prod 3) : trois environnements complets, plus Argo CD, Harbor et Kyverno, dépassent la RAM de la VM (5,3 Go, environ 1,6 Go disponibles).

![ApplicationSet : trois applications dans l'interface](docs/captures/activite8/argocd-applicationset.png)
![Création de l'ApplicationSet et pods des trois environnements](docs/captures/activite8/argocd-3-apps-cli.png)

## Promotion sans reconstruction
`automation/gitops-promote.sh` reprend le digest validé en dev et le recopie dans staging puis dans prod, par **un commit chacun** :

```
- digest: sha256:d4159e72...        (ancienne API)
+ digest: sha256:983ad336...        (API validée en dev)
```

L'image n'est **jamais reconstruite** : la même image, signée une seule fois, est exécutée partout. Le tableau relevé sur le cluster le prouve :

| Environnement | API | Frontend |
|---|---|---|
| dev | `sha256:983ad336e2dfe01a` | `sha256:c98ad2554e11b868` |
| staging | `sha256:983ad336e2dfe01a` | `sha256:c98ad2554e11b868` |
| prod | `sha256:983ad336e2dfe01a` | `sha256:c98ad2554e11b868` |

La signature de l'API promue est vérifiée à la fin du script (`The signatures were verified against the specified public key`), et les trois applications sont `Synced` et `Healthy`.

![Promotion dev, staging, prod et empreintes identiques](docs/captures/activite8/gitops-promotion.png)

**Retour arrière.** Annuler une promotion revient à un `git revert` du commit correspondant sur la branche `gitops` ; Argo CD redéploie alors l'ancienne image signée. Cette opération est décrite dans le runbook (section 45) mais n'a pas été rejouée ici.

---

# Section 41 : CI/CD GitOps avec Jenkins (Q216 à Q218)

## Le pipeline
Le `Jenkinsfile` déjà présent dans le dépôt enchaîne : tests de l'API et du frontend, Gitleaks, Semgrep, `npm audit`, Dependency-Check, construction des images, Trivy, **publication dans Harbor**, **SBOM Syft** et **signature Cosign**. Cette activité ajoute l'étape manquante, qui fait entrer le **GitOps** : à la fin du pipeline, Jenkins ne déploie rien lui-même, il **met à jour Git**.

```groovy
stage('Mise a jour GitOps') {
  steps {
    withCredentials([string(credentialsId: 'gitops-token', variable: 'GITOPS_TOKEN')]) {
      sh '''
        for img in api portfolio; do
          DIGEST=$(grep -o 'digest: sha256:[a-f0-9]*' push-$img.log | tail -1 | awk '{print $2}')
          test -n "$DIGEST"
          DRY_RUN=0 bash automation/gitops-update.sh dev $img $DIGEST
        done
      '''
    }
  }
}
```

`automation/gitops-update.sh <env> <api|portfolio> <sha256:...>` remplace le digest dans l'overlay demandé de la branche `gitops`, puis commit et push. Par défaut (`DRY_RUN=1`) il affiche seulement le changement et l'annule. Seul **dev** est mis à jour automatiquement : staging et prod passent par la promotion de la section 40, avec relecture.

![Étape Jenkins ajoutée](docs/captures/activite8/jenkinsfile-etape-gitops.png)
![Test à blanc : un seul digest change, rien n'est commité](docs/captures/activite8/gitops-update-dry-run.png)

## Ce qui a été fait, et ce qui ne l'a pas été
- Le **script** a été testé à blanc, puis exécuté pour de vrai (section 42 : mises à jour de dev, staging et prod, suivies par Argo CD).
- Le pipeline Jenkins **n'a pas été rejoué en entier** : Dependency-Check, Semgrep et Trivy dépassent la RAM disponible à côté de K3s, d'Argo CD et de Harbor. La chaîne a été reproduite à la main : construction (`automation/api-layer.sh`), publication, signature Cosign, puis `gitops-update.sh`.
- L'identifiant Jenkins `gitops-token` (jeton GitHub limité au dépôt) est à créer **à la main** dans Jenkins ; il n'est ni dans Git ni dans ce document.
- **Limite connue :** Jenkins publie dans le projet Harbor `devsecops`, alors que le cluster tire depuis le projet `portfolio`. Pour une exécution réelle, il faut un seul projet, ou un robot de lecture sur les deux.

## Migrations de base de données (Q218)
`k8s/gitops-hooks/migration-job.yaml` est un **Job** Argo CD (hook `Sync`, vague 1) qui lance `npx prisma migrate deploy`. Il construit `DATABASE_URL` comme l'API (ConfigMap plus secret, jamais en clair) et s'exécute **après** les ressources de la vague 0, dont PostgreSQL. Un hook `PreSync` aurait échoué sur un environnement vierge, faute de base. Le manifeste est validé (`kubectl apply --dry-run=client`) mais **pas déployé** : le `CMD` de l'image de l'API lance déjà `prisma migrate deploy` au démarrage. Avec plusieurs réplicas, la migration serait lancée plusieurs fois en parallèle ; la recommandation est de retirer la migration du `CMD` une fois le Job activé.

---

# Section 42 : supervision avec Prometheus et Grafana (Q219 à Q225)

```mermaid
flowchart LR
  API[API pods<br/>GET /metrics] -->|scrape 15 s| P[Prometheus<br/>namespace monitoring]
  P --> G[Grafana<br/>conteneur Docker, port 3030]
  P --> R[règles SLO et alertes]
```

## Les métriques de l'API
Le module `api/src/observability.js` (bibliothèque `prom-client`) expose `/metrics` :
- `http_requests_total{method, route, status}` et `http_request_duration_seconds` (histogramme), plus les métriques du processus (mémoire, CPU, démarrage) ;
- un **identifiant de requête** `X-Request-Id` (accepté s'il est valide, sinon généré) repris dans un **journal JSON** par requête, qui servira de fil conducteur entre métriques, journaux et traces.

`/metrics` est en dehors de `/api`, donc l'Ingress ne l'expose pas à l'extérieur : seul Prometheus, dans le cluster, le lit.

**Exemple de métrique (Q222)**, extrait réel de `/metrics` :

```
# HELP http_requests_total Nombre de requetes HTTP
# TYPE http_requests_total counter
http_requests_total{method="GET",route="/api/health",status="200"} 526
http_requests_total{method="POST",route="/api/contact",status="201"} 3
http_request_duration_seconds_sum{method="GET",route="/api/health",status="200"} 0.8357946480000001
```

C'est un **compteur** (`counter`) : il ne fait qu'augmenter, et c'est `rate(...[5m])` qui le transforme en requêtes par seconde. Les étiquettes `method`, `route` et `status` permettent de séparer les erreurs 5xx du reste, ce qui sert ensuite aux SLI de la section 45. L'étiquette `route` contient le **motif** de la route (pas l'URL complète), pour éviter une explosion du nombre de séries.

## Prometheus dans le cluster
`k8s/monitoring/prometheus.yaml` déploie Prometheus (namespace `monitoring`, limite 400 Mo) qui **découvre seul les pods** de l'API : namespaces `portfolio*`, étiquette `app=api`, pod en `Running`, port 4000. Aucune modification des déploiements n'est nécessaire. L'image `prom/prometheus` déjà présente a été importée dans K3s sans téléchargement.

## Grafana
Grafana reste en conteneur Docker (son image pèse 2 Go : l'importer dans K3s doublerait l'espace utilisé), avec `--network host` sur le port **3030** (3001 est occupé par l'ancien portfolio du TP1). Sa configuration est versionnée dans `k8s/monitoring/grafana/` : source de données et tableau de bord **provisionnés par fichiers**. Le mot de passe administrateur est généré au hasard au lancement et rangé hors du dépôt.

Le tableau de bord « API Portfolio : observabilité » contient **onze panneaux** : cibles en ligne, requêtes par seconde par environnement, taux d'erreurs 5xx, latence p95 par route, mémoire de l'API, ancienneté du processus, **journaux Loki** (section 44), **CPU par pod**, **mémoire par pod**, **pods en cours d'exécution** et **redémarrages de conteneurs** (Q221). Les panneaux « requêtes par seconde » et « taux d'erreurs » ont un lien vers l'exploration des journaux Loki.

![Tableau de bord Grafana](docs/captures/activite8/grafana-dashboard-api.png)

*À lire sur la capture (première version du tableau de bord) :* les 4 cibles sont en ligne, le trafic de test (environ 7 à 8 requêtes par seconde) apparaît pour chaque environnement, et le panneau « Taux d'erreurs 5xx » affiche **« No data »** : l'API n'a renvoyé aucune erreur 5xx, donc le numérateur de la division est vide. Ce n'est pas un défaut de mesure.

## CPU, mémoire, pods et redémarrages (Q221)
Deux sources de métriques s'ajoutent à l'API :
- **cAdvisor** (intégré au kubelet) donne le CPU et la mémoire de chaque conteneur. Prometheus le lit **par l'API du cluster** (`/api/v1/nodes/<nœud>/proxy/metrics/cadvisor`), avec le jeton de son compte de service ; le rôle `prometheus-decouverte` reçoit pour cela les droits `nodes`, `nodes/proxy` et `nodes/metrics`. Seules les deux séries utiles (`container_cpu_usage_seconds_total`, `container_memory_working_set_bytes`) des namespaces `portfolio*` sont conservées.
- **kube-state-metrics** (v2.19.1, `k8s/monitoring/kube-state-metrics.yaml`, limite 120 Mo) donne l'état des pods : phase, redémarrages, informations. Il ne lit que les pods (`--resources=pods`) et son rôle est limité à `list` et `watch` sur les pods.

Le tableau de bord complet, en trois parties : le haut (cibles, requêtes, latence), le milieu (CPU et mémoire par pod) et le bas (journaux Loki).

![Tableau de bord Grafana : haut](docs/captures/activite8/dashboard-haut.png)

![Tableau de bord Grafana : mémoire et CPU par pod](docs/captures/activite8/dashboard-milieu-cpu-memoire.png)

![Tableau de bord Grafana : journaux Loki](docs/captures/activite8/dashboard-bas-logs.png)

*À lire sur les captures :* chaque pod (dev, staging, prod, API, frontend, PostgreSQL) a sa propre courbe ; on voit le pic de CPU et de mémoire au moment du redéploiement (nouveaux pods), puis le retour au calme. L'ancienneté du processus du nouveau pod repart de zéro.

## Le scraping vu par Prometheus
Avant que l'API 1.2 (avec `/metrics`) soit promue, seul dev répond :

![Cibles Prometheus : 1 sur 5](docs/captures/activite8/prometheus-targets-avant.png)

- `404 Not Found` (staging et prod) : l'API 1.0 existe mais n'a pas de `/metrics`.
- `connection refused` (namespace `portfolio`) : ancien déploiement hors GitOps.

L'API 1.2 est construite par `automation/api-layer.sh`, publiée dans Harbor, **signée** puis déployée **par Git** : `gitops-update.sh` pour dev, puis le même digest pour staging et prod. Résultat : **4 cibles sur 5 en ligne**, seul l'ancien namespace `portfolio` reste en échec (volontairement conservé pour la démonstration d'alerte de la section 45).

![Cibles Prometheus : 4 sur 5](docs/captures/activite8/prometheus-targets-apres.png)

## Suppression d'un pod (Q225)
Le pod de l'API de dev est supprimé (`kubectl delete pod`). Kubernetes en recrée un, Prometheus le retrouve, et l'ancienneté du processus retombe à zéro :

| | Pod | `up` | Ancienneté du processus |
|---|---|---|---|
| Avant (21:53:01) | `api-58bcbf746d-hwgnh` | 1 | 1092 s |
| Après (21:54:03) | `api-58bcbf746d-m5g5h` (nouveau) | 1 | 43 s |

Le panneau « Ancienneté du processus » de Grafana montre la même chute à zéro.

### Difficultés rencontrées (sections 39 à 42)

| Problème | Cause | Solution |
|---|---|---|
| Installation d'Argo CD : `lookup github.com ... i/o timeout`, `curl` en erreur 35 | DNS et réseau de la VM instables | script tolérant (`--retry`, `helm pull` en boucle) et un seul téléchargement à la fois |
| Port `30080` déjà utilisé | pris par le frontend | Argo CD HTTP sur `30081` |
| Application en `DeadlineExceeded` | le `git fetch` de tout le dépôt prend environ 7 minutes à 27 Ko/s | délais d'expiration du repo-server portés à 900 s |
| `apk add` impossible (`DNS: transient error`) pendant `docker build` | miroir Alpine injoignable depuis la VM | images 1.1 et 1.2 construites par **couche** sur la 1.0 (`automation/api-layer.sh`) |
| Première image 1.2 avec environ 300 paquets de test (`jest`, `babel`, `supertest`) | le script copiait tout `node_modules` de la VM, devDependencies comprises | restriction aux seuls paquets de **production** (`npm ls --omit=dev`), garde-fou sur le nombre de paquets ; image repoussée (+6 Mo seulement) |
| Cibles Prometheus en `404` | API 1.0 sans `/metrics` | promotion de l'API 1.2 par Git |
| Grafana inaccessible sur le port 3001 | l'ancien portfolio du TP1 (PM2) l'occupe | Grafana déplacé sur le port 3030 |
| `cosign sign` sans effet | sortie redirigée, l'invite du mot de passe n'était pas visible | signature relancée seule, sans redirection |

---

# Section 43 : traces OpenTelemetry et Tempo (Q226 à Q230)

```mermaid
flowchart LR
  B[Navigateur] --> F[Frontend Next.js<br/>span serveur]
  F -->|traceparent + X-Request-Id| A[API Express<br/>span HTTP]
  A --> D[(PostgreSQL<br/>span d'écriture)]
  F -->|OTLP HTTP 4318| T[Tempo]
  A -->|OTLP HTTP 4318| T
  T --> G[Grafana Explore]
```

## Ce qui est instrumenté
- **Frontend** : `instrumentation.js` charge `instrumentation.node.js` uniquement si le runtime est Node **et** si `OTEL_EXPORTER_OTLP_ENDPOINT` est défini ; sinon rien ne change. `lib/tracing.js` fournit `tracedFetch` : chaque appel du frontend vers l'API crée un span client, transmet l'en-tête W3C `traceparent` et un identifiant `X-Request-Id`.
- **API** : `api/src/observability.js` **reprend** le contexte reçu dans `traceparent` (la trace continue au lieu de recommencer), crée un span par requête et un span `withSpan` autour de l'écriture en base. Les sondes (`/metrics`, `/api/health`) sont exclues (`SANS_TRACE`) pour ne pas noyer Tempo ; le span Floci n'existe que si Floci est activé.
- **Identifiant de corrélation** : un `X-Request-Id` valide (`^[\w-]{8,64}$`) est conservé, sinon il est généré. Il est présent dans l'attribut de span `request.id`, dans les en-têtes de réponse (`X-Request-Id`, `X-Trace-Id`) et dans les **journaux JSON** (`requestId`, `traceId`).
- Les versions des bibliothèques OpenTelemetry forment une ligne cohérente (API 1.9.1, SDK 2.12.1, exportateur OTLP HTTP 0.223.2).
- **Tempo** tourne en conteneur Docker (comme Grafana) : OTLP HTTP sur le port 4318, interrogation sur 3200. Les images déployées sont l'**API 1.5** et le **frontend 1.1**, signées et promues par Git comme les précédentes.

## La trace complète (Q227 à Q229)
Un `POST /api/contact` envoyé depuis le site avec l'identifiant `demo-correlation-0003` donne une seule trace :

![Trace dans Tempo](docs/captures/activite8/q229-trace-resume.png)

*À lire sur la capture :* le service `portfolio-frontend`, la route `POST /api/contact`, **2 services** et **11 spans** pour 284 ms. Le premier service est le frontend (rendu Next.js), le second l'API.

![Attributs du span](docs/captures/activite8/q229-span-attributs-correlation.png)

*À lire sur la capture :* le span client `POST /api/contact` (statut 201, 81,6 ms) porte l'URL interne `http://api.portfolio-dev.svc.cluster.local:4000/api/contact`, `peer.service = portfolio-api`, l'attribut **`request.id = demo-correlation-0003`** et l'environnement `portfolio-dev`.

La recherche d'une trace se fait aussi en ligne de commande avec TraceQL, par exemple `{ span.request.id = "demo-correlation-0003" }`.

---

# Section 44 : journaux avec Loki et corrélation (Q231 à Q233)

## La chaîne de journalisation
- **Promtail** (conteneur Docker) lit les fichiers de journaux des pods sur la VM et les envoie à **Loki** (conteneur Docker, port 3100) avec les étiquettes `namespace`, `pod`, `container` et `job=pods`.
- L'API et le frontend écrivent des **journaux JSON** : `ts`, `level`, `msg`, `requestId`, `traceId`, `method`, `route`, `status`, `durationMs`.
- Grafana a trois sources de données provisionnées (`k8s/monitoring/grafana/datasource.yml`) : **Prometheus**, **Tempo** et **Loki**. Dans Loki, deux **champs dérivés** (`TraceID`, `RequestID`) transforment les identifiants des journaux en liens vers Tempo ; dans Tempo, `tracesToLogsV2` ajoute le bouton **Related logs** qui ouvre Loki filtré sur la trace.

## Retrouver une requête par son identifiant (Q232)
La requête LogQL `{namespace=~"portfolio-.*"} |= "demo-correlation-0003"` retrouve les journaux du frontend **et** de l'API pour la même requête :

![Journaux Loki filtrés par identifiant](docs/captures/activite8/q232-logs-correlation-id.png)

*À lire sur la capture :* deux lignes, la première du **frontend** (`msg: api_call`), la seconde de l'**API** (`msg: http_request`), avec le **même** `requestId` (surligné) et le **même** `traceId`, et les durées 81 ms côté appelant et 78 ms côté API : la différence est le temps réseau.

![Exploration Loki](docs/captures/activite8/q232-loki-explore.png)

## Des métriques aux traces en trois clics (Q233)
Depuis un span de la trace dans Tempo, **Related logs** ouvre Loki en vue partagée avec la requête `{namespace=~"portfolio-.*"} |= "<traceId>"` :

![De la trace aux journaux](docs/captures/activite8/q233-trace-vers-logs.png)

*À lire sur la capture :* à gauche la trace, à droite les **2 lignes** de journaux de cette trace (`Logs volume : info, Total 2`). Le panneau « Logs » du tableau de bord Grafana (capture de la section 42) permet la même navigation : clic sur une ligne puis « Voir la trace ». Les panneaux « requêtes par seconde » et « taux d'erreurs » mènent aux journaux, ce qui relie **métriques, journaux et traces**.

### Difficultés rencontrées (sections 43 et 44)

| Problème | Cause | Solution |
|---|---|---|
| `next build` refusé (`SecurityFatalError`) | Next.js 16.4.3 touché par des avis de sécurité | passage à **Next.js 16.4.6** (et `eslint-config-next`) |
| Aucune trace du frontend dans Tempo à la première recherche | délai d'ingestion de Tempo | nouvelle recherche quelques secondes plus tard |
| Span Floci trompeur dans les traces | Floci désactivé mais span créé | span créé **seulement si Floci est activé** ; sondes exclues des traces (API 1.5) |
| Pods impossibles à créer pendant que Kyverno était arrêté | webhook de vérification des images en mode bloquant | redémarrage de Kyverno, suppression des ReplicaSet en échec |
| `DiskPressure` sur le nœud avec 10 % de disque libre | K3s impose 10 % de récupération minimale après éviction | `eviction-minimum-reclaim` abaissé à 1 % (0 % est refusé) et disque agrandi de 70 à 100 Go |

---

# Section 45 : SLI, SLO, alertes et runbook (Q234 à Q237)

## Indicateurs et objectifs

| | Indicateur (SLI) | Objectif (SLO) |
|---|---|---|
| Disponibilité | part des requêtes qui **ne sont pas** des erreurs 5xx | **99 %** sur 30 jours (budget d'erreur : 1 %) |
| Latence | p95 de `http_request_duration_seconds` | inférieur à **500 ms** |

**SLI, SLO, SLA (Q235)** :
- le **SLI** (*Service Level Indicator*) est une **mesure** : par exemple « 99,7 % des requêtes ont réussi sur 1 heure » ;
- le **SLO** (*Service Level Objective*) est l'**objectif interne** fixé sur cette mesure : « au moins 99 % sur 30 jours » ; l'écart entre 100 % et le SLO est le **budget d'erreur** ;
- le **SLA** (*Service Level Agreement*) est le **contrat** passé avec le client, avec des conséquences (remboursement, pénalité) si l'engagement n'est pas tenu. Il est en général **moins exigeant** que le SLO, pour garder une marge.

Dans ce projet il n'y a pas de client : il y a des SLI et des SLO, pas de SLA.

Les SLI sont calculés par des **règles d'enregistrement** Prometheus (`api:http_error_ratio:rate5m`, `...:rate1h`, `api:http_latency_p95:rate5m`).

## Alertes
Les règles sont dans `k8s/monitoring/rules/api-slo.yml`, **validées avec `promtool check rules`** (`SUCCESS: 7 rules found`), puis injectées dans la ConfigMap de Prometheus.

| Alerte | Condition | Gravité |
|---|---|---|
| `ApiTargetDown` | `up{job="api"} == 0` pendant 1 min | warning |
| `ApiErrorBudgetFastBurn` | taux d'erreurs 5xx supérieur à 14,4 % sur 5 min **et** sur 1 h, pendant 2 min | critical |
| `ApiLatencyP95High` | p95 supérieur à 500 ms pendant 5 min | warning |
| `ApiSloViolated` | disponibilité sur 1 h inférieure au SLO de 99 % (`1 - api:http_error_ratio:rate1h < 0.99`) pendant 5 min | critical |

Le seuil **14,4** est le *burn rate* classique : à ce rythme, le budget mensuel de 1 % serait consommé à raison de 2 % par heure (14,4 × 1 h ÷ 720 h). Les deux fenêtres (5 min et 1 h) évitent de déclencher sur un pic très court.

Résultat relevé dans Prometheus, quelques minutes après le déploiement : l'ancien déploiement hors GitOps (`portfolio`, API 1.0 sans `/metrics`) déclenche bien l'alerte :

```
1 alerte(s)
   ApiTargetDown portfolio api-7c87585bbd-v7525 firing
```

## Runbook
La procédure à suivre est dans `docs/runbooks/api-indisponible.md` : symptôme et impact, diagnostic dans l'ordre (environnement, événements du pod, journaux avec le `requestId`, base de données, dernier changement sur la branche `gitops`), résolution (retour au digest précédent par `git revert`, suppression du pod, image non signée), escalade et après-incident. Chaque alerte contient une annotation `runbook` qui contient l'**adresse complète** du fichier sur GitHub (`https://github.com/soulaymahableni/devsecops-portfolio-next/blob/main/docs/runbooks/api-indisponible.md`), cliquable depuis l'interface de Prometheus.

**Limite assumée :** il n'y a pas d'Alertmanager (trop lourd pour la VM) : les alertes sont visibles dans l'interface de Prometheus et dans Grafana, mais aucun message n'est envoyé (courriel, Slack...).

---

# Limites et réglages de laboratoire (sections 36 à 46)

- **RAM** : 5,3 Go au total. Les réplicas des environnements GitOps sont réduits (dev 1, staging 1, prod 2) et les composants lourds (Kyverno, Prometheus, Grafana, Harbor, Argo CD) sont allégés.
- **Seuil d'éviction du kubelet abaissé à 5 %** dans `/etc/rancher/k3s/config.yaml`, avec une **récupération minimale de 1 %** (`eviction-minimum-reclaim`, 0 % est refusé) : sans cela K3s garde le nœud en `DiskPressure` tant qu'il reste moins de 15 % de disque libre. Réglage de laboratoire, à ne pas reproduire en production.
- **Disque agrandi de 70 à 100 Go** (LVM : `growpart`, `pvresize`, `lvextend -r`) après le `DiskPressure`.
- **Next.js 16.4.6** : mise à niveau de sécurité imposée par la construction (16.4.3 est refusé).
- **Loki, Promtail, Tempo et Grafana** sont des **conteneurs Docker** sur la VM, pas des pods K3s (RAM limitée). Promtail doit pouvoir joindre Loki malgré ufw.
- **Le span Floci** n'apparaît dans les traces que si Floci est activé (docker-compose).
- **Jenkins** : les nouvelles étapes du `Jenkinsfile` (GitOps, k6, ZAP) sont écrites et leurs scripts ont été **exécutés à la main** sur la VM ; le pipeline n'a pas été rejoué en entier.
- **Prometheus** conserve 6 heures de données dans un `emptyDir` : tout est perdu au redémarrage du pod. Les images `prom/prometheus` et `grafana/grafana` sont en `latest` (à épingler).
- **Harbor** : ufw filtre le trafic entre conteneurs. Après un redémarrage de la VM, le pont Docker de Harbor peut perdre son adresse (`sudo ip addr add 172.19.0.1/16 dev br-...`).
- **Signatures Cosign** sans journal de transparence (`--tlog-upload=false`) ; la politique Kyverno l'ignore. Acceptable pour un registre privé de laboratoire.
- **K3s** : la version réelle du cluster est `v1.36.6+k3s1` (le README de l'activité 7 indique `v1.37.2`).

# Section 46 : DAST avec OWASP ZAP et test de charge avec k6 (Q238 à Q242)

```mermaid
flowchart LR
  J[Jenkins : build, scans, signature] --> D[Mise à jour GitOps : DEV]
  D --> Z1[ZAP sur DEV]
  Z1 --> S[Promotion STAGING par Git]
  S --> K[k6 sur STAGING]
  K --> Z2[ZAP sur STAGING]
  Z2 --> P[Promotion PROD par Git]
```

Les contrôles dynamiques (le site tourne vraiment, on l'attaque ou on le charge de l'extérieur) viennent **après** les contrôles statiques (Gitleaks, Semgrep, Trivy) et **avant** la production : la promotion vers PROD n'a lieu que si STAGING a tout réussi.

## Les scripts (dossier `automation/`)
| Script | Rôle |
|---|---|
| `url-cible.sh` | donne l'adresse du frontend d'un environnement (`dev`, `staging`, `prod`) |
| `attendre-deploiement.sh` | attend qu'**Argo CD** ait déployé l'empreinte voulue et que les pods soient prêts (sinon, le test viserait l'ancienne version) |
| `dast-zap.sh` | exécute `zap-baseline.py` (analyse passive + exploration, **sans attaque active**) dans un conteneur et **échoue (code 1)** si une alerte de risque élevé est trouvée (`ZAP_FAIL_ON=medium` pour durcir) |
| `load-k6.sh` | exécute le test k6 `tests/load/smoke.js` |

Le `Jenkinsfile` reçoit cinq étapes après « Mise a jour GitOps » : **DAST ZAP (DEV)**, **Promotion STAGING**, **Tests de charge k6 (STAGING)**, **DAST ZAP (STAGING)** et **Promotion PROD**. Les rapports sont archivés (`zap-out/`, `k6-out/`). `gitops-update.sh` échoue maintenant si le `git push` échoue (avant, il affichait un succès à tort quand le réseau était coupé).

## Test de charge k6 sur STAGING
Le test (`tests/load/smoke.js`) simule des visiteurs qui ouvrent l'accueil et la page des projets : montée à **10 utilisateurs virtuels** en 15 s, palier de 30 s, descente de 5 s. Les **seuils** font échouer le test :

| Seuil | Valeur |
|---|---|
| requêtes en échec (`http_req_failed`) | moins de 1 % |
| latence p95, globale et par page | moins de 1500 ms (modifiable avec `P95_MS`) |
| vérifications (statut 200) | plus de 99 % |

Résultat sur STAGING (`docs/resultats/k6-staging.txt`) :

| Mesure | Résultat |
|---|---|
| requêtes | 622 en 50 s (12,3 par seconde), **0 en échec** |
| vérifications | **622 sur 622** réussies |
| latence p95 | **503 ms** (accueil 562 ms, projets 448 ms), moyenne 156 ms, maximum 935 ms |
| conclusion | tous les seuils respectés, code de sortie 0 |

**Preuve que le pipeline s'arrêterait (Q241).** Le même test avec un seuil impossible (`P95_MS=1`, soit 1 ms) échoue : k6 écrit `thresholds on metrics 'http_req_duration, ...' have been crossed` et se termine avec le **code 99** (`docs/resultats/k6-seuil-echec.txt`). Jenkins traite tout code différent de 0 comme un échec : la promotion vers PROD n'aurait pas lieu.

Pour que le test reste honnête, il faut que STAGING soit **comparable** à PROD : mêmes images (promues par la même empreinte), mais moins de réplicas dans ce laboratoire (1 contre 2).

<!-- ZAP:DEBUT -->
## Analyse OWASP ZAP et correction (Q238 à Q240)

Le scan `zap-baseline.py` (passif, sans attaque) cherche surtout des **protections HTTP manquantes**. Sur un site Next.js livré par défaut, les trois constats classiques sont : aucun en-tête anti-clickjacking, aucune politique de sécurité du contenu (CSP) et un en-tête `X-Powered-By: Next.js` qui annonce la technologie.

### Correction appliquée
Le fichier `next.config.mjs` ajoute des **en-têtes de sécurité** à toutes les réponses du frontend et supprime `X-Powered-By` (`poweredByHeader: false`) :

| En-tête | Ce qu'il empêche |
|---|---|
| `X-Content-Type-Options: nosniff` | le navigateur qui devine le type d'un fichier et exécute un contenu déguisé |
| `X-Frame-Options: DENY` et `frame-ancestors 'none'` | l'affichage du site dans un cadre d'un autre site (**clickjacking**) |
| `Content-Security-Policy` | le chargement de scripts, images ou formulaires venant d'ailleurs que du site (limite les attaques **XSS**) |
| `Referrer-Policy` | la fuite de l'adresse complète vers les sites externes |
| `Permissions-Policy` | l'accès à la caméra, au micro et à la géolocalisation |
| suppression de `X-Powered-By` | l'annonce de la technologie utilisée |

**Limite de la CSP :** `script-src` et `style-src` gardent `'unsafe-inline'`, car Next.js injecte de petits scripts en ligne. Une CSP stricte avec **nonce** (valeur aléatoire par requête) serait meilleure, mais demande un rendu dynamique et plus de réglages ; elle est notée comme amélioration.

### Preuve avant / après
Même requête (`curl -sI`) sur le service frontend de chaque environnement (`docs/resultats/en-tetes-avant-apres.txt`) :

| | staging (frontend **1.1**, avant) | dev (frontend **1.2**, après) |
|---|---|---|
| `X-Powered-By` | `Next.js` | absent |
| `X-Content-Type-Options` | absent | `nosniff` |
| `X-Frame-Options` | absent | `DENY` |
| `Content-Security-Policy` | absent | présente |
| `Referrer-Policy` | absent | `strict-origin-when-cross-origin` |
| `Permissions-Policy` | absent | présente |

### Déploiement de la correction (sans rien déployer à la main)
1. L'image **frontend 1.2** est construite et publiée dans Harbor (`sha256:9bb63b80c11dd650859a35ad4d8e295d57de6aa7af82145a20b4c9a638cfc6e7`).
2. Elle est **signée avec Cosign** (la politique Kyverno refuserait une image non signée).
3. `gitops-update.sh` écrit l'empreinte dans la branche `gitops` ; **Argo CD** déploie en dev et `attendre-deploiement.sh` attend que les pods soient prêts. Kyverno a accepté l'image signée.

### Rapport ZAP : avant et après (Q238 à Q240)
Même commande sur le même environnement (STAGING), avant puis après le déploiement du frontend 1.2 (`docs/resultats/zap-avant.txt` et `docs/resultats/zap-apres.txt`) :

| Risque | Alerte | Avant (1.1) | Après (1.2) |
|---|---|---|---|
| Medium | CSP absente (`Content Security Policy (CSP) Header Not Set`) | ✗ 5 | ✅ corrigée |
| Medium | En-tête anti-clickjacking absent | ✗ 5 | ✅ corrigée |
| Medium | `CSP: script-src unsafe-inline` | : | ⚠️ nouvelle (5) |
| Medium | `CSP: style-src unsafe-inline` | : | ⚠️ nouvelle (5) |
| Low | `X-Content-Type-Options` absent | ✗ 5 | ✅ corrigée |
| Low | Fuite `X-Powered-By` | ✗ 5 | ✅ corrigée |
| Low | `Permissions-Policy` absent | ✗ 5 | ✅ corrigée |
| Low | `Cross-Origin-Embedder/Opener/Resource-Policy` | ✗ 3 + 3 + 5 | ✗ inchangées |
| Informational | 3 alertes d'information (URL, contenu non stockable ou cacheable) | 3 | 3 |
| | **Total** | **11** | **8** |

- **Alertes de niveau élevé : 0 avant comme après** : le seuil du script (`ZAP_FAIL_ON=high`) n'aurait donc pas bloqué le pipeline. Avec `ZAP_FAIL_ON=medium`, il bloquerait dans les deux cas : c'est le seuil à choisir selon l'exigence voulue.
- **5 alertes corrigées** (CSP absente, anti-clickjacking, `nosniff`, `X-Powered-By`, `Permissions-Policy`).
- **Deux alertes Medium apparaissent** : elles n'existaient pas avant, parce que ZAP ne jugeait pas une CSP qui n'existait pas. Elles décrivent la limite connue de notre CSP : `'unsafe-inline'` est conservé car Next.js injecte de petits scripts en ligne. Le nombre d'alertes Medium reste à 2, mais leur nature change : de « aucune protection » à « protection avec une faiblesse connue ». La corriger demande une CSP à **nonce** (valeur aléatoire par requête, rendu dynamique).
- **Les trois en-têtes `Cross-Origin-*`** (isolation entre sites) ne sont pas ajoutés : ils peuvent empêcher le chargement de ressources externes et n'apportent presque rien à un portfolio statique. Choix assumé.

**Ajustements de laboratoire (honnêtes) :** le premier scan, avec une exploration de 2 minutes, est resté bloqué 31 minutes : la VM n'a que 5,4 Go de RAM (2,7 Go de swap utilisés). Il a été relancé avec une exploration de **1 minute** et une durée maximale de **8 minutes** (`-m 1 -T 8` dans `dast-zap.sh`), après avoir mis Grafana et Tempo en pause pour libérer de la mémoire. L'image ZAP (1,1 Go) a été téléchargée par morceaux avec reprise : le réseau coupait chaque connexion à 100 Mo.
<!-- ZAP:FIN -->

### Difficultés rencontrées (section 46)
| Problème | Cause | Solution |
|---|---|---|
| `docker pull` de ZAP en échec en boucle (`connection reset by peer`, `unexpected EOF`) | le réseau coupe chaque connexion à 100 Mo exactement, et Docker recommence la grosse couche à zéro | téléchargement des couches par morceaux avec reprise (`curl -C -`) puis `docker load` |
| Deux téléchargements lancés en même temps | commande relancée, deux processus écrivaient dans le même fichier (« 27 / 26 Mo ») | arrêt de tous les processus, une seule copie relancée |
| `gitops-update.sh` affichait un succès alors que le push échouait | code de retour ignoré | le script sort en erreur si le push échoue |

---


---

# Activité 9 : sections 47 à 52 (Q243 à Q268)

**État honnête.** Les **sections 47 à 52 ont toutes été réalisées dans le laboratoire**, avec des preuves (captures et fichiers `docs/resultats/`). Les limites réelles sont les suivantes :
- la VM n'a que 10 Go de RAM : K3s, Harbor, Argo CD, Prometheus, Kyverno, CloudNativePG, Velero, Linkerd et les runners ARC y tournent ensemble. Il a fallu arrêter les conteneurs de supervision (Grafana, Loki, Tempo, etc.) et redémarrer K3s plusieurs fois pour libérer de la mémoire ;
- le service mesh réalisé est **Linkerd** (plus léger), pas Istio ; la comparaison avec Istio est rédigée (Q262, Q265) ;
- **Keycloak** (section 50) a été testé avec un conteneur Docker en mode développement et l'API lancée sur la VM, pas redéployé dans K3s ;
- les sauvegardes (CloudNativePG, Velero) visent le S3 émulé **Floci**, pas un vrai S3 AWS ;
- les jetons et mots de passe de démonstration sont saisis à la main et ne sont jamais écrits dans le dépôt.

| Section | Questions | État |
|---|---|---|
| 47 Progressive Delivery | 243-248 | ✅ Q243 à Q248 réalisées avec captures ; Q248 : feature flag OpenFeature implémenté et prouvé (activation sans redéploiement) |
| 48 CloudNativePG | 249-252 | ✅ cluster `pg-demo` installé, sauvegarde vers le S3 de Floci réalisée (Q252) |
| 49 Velero | 253-256 | ✅ installé, sauvegarde vers le S3 de Floci, suppression et restauration d'un namespace prouvées |
| 50 Keycloak | 257-261 | ✅ réalisé (testé sur la VM, pas redéployé dans K3s) |
| 51 Service Mesh | 262-265 | ✅ Linkerd installé, injection automatique et mTLS prouvés (Q263-Q264) ; comparaisons Q262 et Q265 rédigées |
| 52 CI/CD avancée | 266-268 | ✅ OIDC expliqué et utilisé (provenance) ; runners ARC éphémères installés et job exécuté dans K3s |

## Section 47 : Progressive Delivery (Q243 à Q248)

Les fichiers sont dans `k8s/rollouts/` :

| Fichier | Rôle |
|---|---|
| `api-bluegreen.yaml` | **Blue/Green** (Q244) : la nouvelle version est déployée à côté de l'ancienne, testée par un service de prévisualisation, puis le trafic bascule d'un coup à la promotion (`autoPromotionEnabled: false`) |
| `api-canary.yaml` | **Canary** (Q245-Q246) : progression **10 % → 25 % → 50 % → 100 %** avec une pause de 30 s à chaque palier et une analyse après le premier palier |
| `analysis-erreurs-5xx.yaml` | **Rollback automatique** (Q247) : `AnalysisTemplate` qui interroge Prometheus ; si le taux d'erreurs 5xx dépasse **5 %**, Argo Rollouts annule la progression et revient à la version stable |

### Ce qui a été fait, avec les preuves

**Installation (Q243).** `kubectl create namespace argo-rollouts`, puis le manifeste officiel d'Argo Rollouts (v1.10.2). Deux difficultés : les définitions de ressources (CRD) sont trop grosses pour `kubectl apply` (« metadata.annotations: Too long ») : il faut `kubectl apply --server-side` ; et l'image de `quay.io` n'a pas pu être téléchargée par K3s (`i/o timeout`) : elle a été téléchargée avec Docker (avec reprise) puis importée dans K3s (`docker save | k3s ctr images import -`). Résultat : `argo-rollouts-... 1/1 Running`. Le plugin `kubectl-argo-rollouts` permet de suivre les déploiements.

**Blue/Green (Q244)**, `docs/resultats/rollouts-bluegreen.txt` : la version 1.4 est active ; on déploie la 1.5, qui démarre **à côté** (« preview », sans trafic de production), puis `promote` bascule d'un coup.

![Blue/Green : 1.4 active](docs/captures/activite8/q244-bluegreen-blue-actif.png)

![Blue/Green avant et après promotion](docs/captures/activite8/q244-bluegreen-avant-apres-promotion.png)

*À lire sur la capture :* avant la promotion, **deux** ReplicaSets existent (`revision:1 stable,active` en 1.4 et `revision:2 preview` en 1.5) et le statut est `Paused / BlueGreenPause` ; après, la 1.5 est `stable,active` et l'ancien ReplicaSet est `ScaledDown`.

**Canary (Q245 et Q246)**, `docs/resultats/rollouts-canary.txt` : 4 pods, passage de la 1.4 à la 1.5.

| Heure | Palier | Poids réel | Remarque |
|---|---|---|---|
| 20:53:01 | 10 % (pause 30 s) | 20 % | avec 4 pods, le plus petit pas est 1 pod sur 4 |
| 20:53:58 | analyse Prometheus | | `AnalysisRun ✔ Successful` (3 mesures) |
| 20:54:24 | 25 % | 25 % | |
| 20:55:51 | 50 % | 50 % | |
| 20:56:17 | 100 % | 66 % puis 100 % | |

![Canary : début de la progression](docs/captures/activite8/q245-canary-progression-1.png)

![Canary : paliers 50 % et 100 %](docs/captures/activite8/q246-canary-progression-2.png)

**Rollback automatique (Q247)**, `docs/resultats/rollouts-rollback.txt`. L'`AnalysisTemplate` interroge Prometheus : taux d'erreurs 5xx de l'API sur la dernière minute (`sum(rate(http_requests_total{status=~"5.."}[1m])) / sum(rate(http_requests_total[1m]))`) ; le seuil par défaut est de **5 %** (`failureLimit: 0`).

![Rollback automatique](docs/captures/activite8/q247-rollback-automatique.png)

*À lire sur la capture :* après le déploiement d'une nouvelle version, `AnalysisRun ✖ Failed`, puis `RolloutAborted: ... Metric "erreurs-5xx" assessed Failed`, statut `Degraded` et, surtout, `devsecops-api:1.5 (stable)` : la version précédente reste en service, **sans intervention humaine**.

**Limite assumée de cette preuve :** l'API n'a pas de route qui renvoie des erreurs 5xx, et je ne voulais pas la casser. La panne a donc été **simulée en rendant le seuil de l'analyse impossible** (`erreurs < -1`), puis remis à 5 %. Cela prouve le mécanisme (Prometheus, analyse, abandon automatique), pas la détection d'une vraie régression. Le déploiement des Rollouts a été fait avec `kubectl apply` dans `portfolio-dev`, **pas** par la branche `gitops` : ce sont des essais de laboratoire, non gérés par Argo CD.

**Incident pendant l'essai :** avec 4 pods Canary, 1 pod Blue/Green et Argo Rollouts en plus du reste, la mémoire est tombée à 190 Mo libres ; Kyverno (qui vérifie les signatures de toutes les images) a redémarré, et pendant ce temps plus aucun pod ne pouvait être créé (`no endpoints available for service "kyverno-svc"`). Le Rollout Canary a été supprimé après avoir pris ses preuves, ce qui a libéré la mémoire et fait revenir Kyverno. C'est un bon exemple de pourquoi Kyverno est en mode bloquant : un service de sécurité arrêté ne laisse pas passer d'image non vérifiée.

Les pods des manifestes respectent les mêmes règles que le reste du dépôt (`runAsNonRoot`, `allowPrivilegeEscalation: false`, profil seccomp, limites de mémoire).

### Déploiement technique et activation fonctionnelle (Q248)
- Le **déploiement technique** met une nouvelle version du code en production : image, pods, trafic. C'est une opération d'infrastructure, qui comporte un risque (bug, régression) et qu'on annule par un **rollback**.
- L'**activation fonctionnelle** rend une fonctionnalité visible aux utilisateurs. Avec un **feature flag** (OpenFeature), le code est déjà déployé mais « éteint » ; on l'allume par une valeur de configuration, pour un pourcentage d'utilisateurs ou un groupe, sans redéployer, et on l'éteint aussitôt en cas de problème.

Séparer les deux réduit le risque : on peut déployer souvent et en continu (le code dormant ne change rien), puis décider **quand** et **pour qui** activer. L'OpenFeature est le standard ouvert qui évite de dépendre d'un fournisseur de flags. Il n'a pas été ajouté à l'API dans ce laboratoire.

#### Implémentation et preuve (Q248)

- **Code** : SDK `@openfeature/server-sdk` avec un fournisseur maison `FileFlagProvider` (`api/src/features.js`) qui lit le fichier `/etc/feature-flags/flags.json`, monté depuis le ConfigMap `feature-flags` (relecture toutes les secondes).
- **Flag** : `disponibilite-freelance` (désactivé par défaut). Quand il est actif, `GET /api/profile` ajoute le champ `disponibilite`. `GET /api/features` liste l'état des flags.
- **Activation** : `automation/feature-flag.sh <env> <on|off>` modifie uniquement le ConfigMap dans la branche `gitops` ; Argo CD synchronise, kubelet met à jour le fichier dans le pod.
- **Preuve** (`docs/resultats/q248-openfeature.txt`, captures dans `docs/captures/activite9/`) : le même pod `api-9dd6b7ff7-d25dv` (compteur de redémarrages inchangé entre les deux mesures, aucune nouvelle image ; captures `q248-01-avant-flag-false.png` et `q248-02-apres-flag-true.png`) passe de `{"disponibilite-freelance":false}` à `{"disponibilite-freelance":true}` et le profil expose `"disponibilite":"Disponible pour missions freelance et stage PFE"`.
- **Conclusion** : le déploiement technique (image signée, promue par Argo CD) est séparé de l'activation fonctionnelle (flag). Staging et prod restent à `false`.


**Captures Q248** :

![Q248 avant : flag à false](docs/captures/activite9/q248-01-avant-flag-false.png)

![Q248 après : flag à true, même pod](docs/captures/activite9/q248-02-apres-flag-true.png)

## Section 48 : CloudNativePG (Q249 à Q252)

### Comparaison (Q251)
| | PostgreSQL en Deployment classique (notre laboratoire) | CloudNativePG |
|---|---|---|
| Mise en place | un Deployment, un PVC, un Service | un opérateur et un objet `Cluster` |
| Haute disponibilité | un seul pod : s'il tombe, la base est indisponible le temps du redémarrage | un primaire et des réplicas, **bascule automatique** |
| Sauvegarde | à écrire soi-même (`pg_dump`, cron) | **sauvegardes et restauration à un instant donné** intégrées, vers un stockage S3 |
| Mises à jour | manuelles | mises à jour progressives gérées par l'opérateur |
| Coût dans le laboratoire | faible | opérateur + au moins 2 pods PostgreSQL : trop lourd pour 5,4 Go |

### Installation et sauvegarde (Q249 à Q252)
- **Opérateur** : CloudNativePG et le plugin Barman Cloud (déjà installés par Helm, `cnpg-system`), `cert-manager` en prérequis.
- **Cluster** : `k8s/cnpg/20-cluster.yaml`, namespace `cnpg-demo`, 1 instance PostgreSQL 18.7 (image minimale), volume de 1 Gio.
- **Sauvegarde** : `k8s/cnpg/10-objectstore.yaml` (`ObjectStore` vers le bucket `cnpg-backups` de **Floci**, `http://192.168.190.141:4566`) et `k8s/cnpg/30-backup.yaml` (`Backup` en méthode `plugin`).
- **Preuve** (`docs/resultats/q252-cnpg-backup.txt`) : `Cluster in healthy state`, `Backup pg-demo-backup-1 : completed`, et le bucket contient `pg-demo/base/.../data.tar` (copie complète) et les fichiers `wals/` (journal des transactions, base de la restauration à un instant donné).
- **Incident résolu** : l'initialisation échouait (`failed to receive message: timeout`). Le noyau de la VM refusait les signaux entre processus du pod (`apparmor="DENIED" operation="signal"`, visible avec `dmesg`). Correction : `podSecurityContext.appArmorProfile: Unconfined` limité à ce cluster de laboratoire (même réglage que le TP24). Cette dérogation ne serait pas conservée en production. Par ailleurs, l'image `system` (volumineuse) était trop lente à télécharger ; l'image `minimal` est suffisante avec le plugin de sauvegarde.

**Captures Q249 à Q252** :

![Q249-Q250 cluster en bonne santé](docs/captures/activite9/q249-cnpg-cluster-healthy.png)

![Q252 sauvegarde terminée et fichiers dans le S3 de Floci](docs/captures/activite9/q252-backup-completed-s3.png)

## Section 49 : Velero (Q253 à Q256)

- **Installation (Q253)** : Helm, chart `vmware-tanzu/velero` 12.2.6 (Velero 1.18.2) avec le plugin `velero-plugin-for-aws` ; valeurs dans `k8s/velero/values.yaml`. Le lieu de stockage `floci` (bucket `velero`, `s3Url` du S3 de Floci, `s3ForcePathStyle`) est en phase `Available`. Les identifiants (`test`) sont dans un secret créé hors de Git.
- **Application de démonstration** : namespace `velero-demo` (`k8s/velero/demo.yaml` : un Deployment `whoami`, un Service, un ConfigMap `message`). Choix volontaire : on n'a pas supprimé `portfolio-dev`, que gère Argo CD (qui l'aurait recréé en concurrence avec la restauration).
- **Sauvegarde (Q254)** : `k8s/velero/backup.yaml` (objet `Backup` `velero-demo-1`) : phase `Completed`, 17 objets, archive `backups/velero-demo-1/velero-demo-1.tar.gz` visible dans le bucket de Floci.
- **Suppression (Q255)** : `kubectl delete namespace velero-demo` : le namespace n'existe plus (`NotFound`).
- **Restauration (Q256)** : `k8s/velero/restore.yaml` (objet `Restore`) : phase `Completed`, le déploiement `whoami` redevient `1/1 Running`, le ConfigMap retrouve son texte. Un avertissement est normal : Velero n'écrase pas `kube-root-ca.crt`, recréé par Kubernetes.
- Preuve détaillée : `docs/resultats/q253-q256-velero.txt`.
- **Durcissement** : après la démonstration, `demo.yaml` a reçu un `securityContext` (non-root, `allowPrivilegeEscalation: false`, système de fichiers en lecture seule, port 8080) pour satisfaire les règles Semgrep du pipeline. La sauvegarde et la restauration ont été jouées avec la version précédente du manifeste ; le mécanisme prouvé est le même.
- **Limite** : `snapshotVolumes: false` et pas d'agent de nœud ; seuls les objets Kubernetes sont sauvegardés, pas le contenu des volumes (la demo n'en a pas). Pour des volumes, il faudrait activer le plugin de sauvegarde de fichiers (`node-agent`).

**Captures Q253 à Q256** :

![Q253 Velero installé, stockage Available](docs/captures/activite9/q253-velero-installe.png)

![Q253-Q254 Velero et sauvegarde](docs/captures/activite9/q253-velero-installe1.png)

![Q255 namespace supprimé](docs/captures/activite9/q255-namespace-supprime.png)

![Q256 restauration terminée](docs/captures/activite9/q256-velero-restauration.png)

## Section 50 : Keycloak (Q257 à Q261) : réalisé
**Q257-Q258 : Keycloak et le realm.** Keycloak 26.6.4 tourne dans un conteneur Docker (mode `start-dev`, port 8180, mémoire limitée à 1 Go). Le realm `portfolio` est importé depuis `keycloak/portfolio-realm.json` : rôles `user`, `developer`, `admin`, client public `portfolio-frontend` (avec un mapper qui ajoute l'audience `portfolio-api` au jeton), client `portfolio-api`, et trois utilisateurs de test (alice : user ; bob : user + developer ; carol : user + developer + admin). Le mot de passe de démonstration est saisi au démarrage par `keycloak/start.sh` : il n'est écrit dans aucun fichier du dépôt.

**Q259 : le jeton.** Le jeton de carol contient `iss = http://192.168.190.141:8180/realms/portfolio`, `aud = portfolio-api` et `realm_access.roles = admin, developer, user` (capture `docs/captures/activite9/q259-jeton-carol.png`).

**Q260-Q261 : validation dans l'API et contrôle de rôle.** `api/src/auth.js` vérifie la signature du jeton (clés publiques JWKS de Keycloak, bibliothèque `jose`), l'expiration, l'émetteur et l'audience, puis les rôles. Trois routes protégées : `/api/me` (jeton valide), `/api/developer/info` (rôle developer ou admin), `/api/admin/secret` (rôle admin). Résultat réel du script `keycloak/verifier.sh` :

| Utilisateur | /api/me | /api/developer/info | /api/admin/secret |
|---|---|---|---|
| sans jeton | 401 | 401 | 401 |
| alice (user) | 200 | 403 | 403 |
| bob (user, developer) | 200 | 200 | 403 |
| carol (admin) | 200 | 200 | 200 |
| jeton falsifié | 401 | 401 | 401 |

Capture : `docs/captures/activite9/q260-matrice-roles.png`. Détails dans `docs/resultats/q257-q261-keycloak.txt`. 14 tests unitaires (`api/tests/auth.test.js`) couvrent les cas de refus (mauvaise signature, jeton expiré, mauvaise audience, mauvais émetteur).

**Limite honnête.** Le test a été fait avec l'API lancée sur la VM contre le Keycloak réel. L'API n'a pas été redéployée dans le cluster K3s avec cette configuration (limite de mémoire), et Keycloak tourne en mode développement (HTTP, base interne), ce qui ne convient pas à la production.

## Section 51 : Service Mesh (Q262 à Q265)

### Istio ou Linkerd (Q262)
| | Istio | Linkerd |
|---|---|---|
| Complexité | riche, nombreux objets (`VirtualService`, `DestinationRule`...) | plus simple, installation courte |
| Poids | plus lourd (plan de contrôle et proxys Envoy) | plus léger (proxys en Rust) |
| mTLS | à activer par `PeerAuthentication` | activé **par défaut** entre les pods injectés |
| Pour ce laboratoire | trop gourmand en RAM | **choisi et installé** (Q263) |

### Répartition de trafic et Canary d'Argo Rollouts (Q265)
Une règle de maillage (`VirtualService` avec `weight: 90` et `weight: 10`) répartit les requêtes **entre deux versions déjà en place**, de façon précise (au pourcentage de requêtes), mais elle ne décide rien : c'est à une personne de changer les poids. Le **Canary d'Argo Rollouts** automatise la progression (10 → 25 → 50 → 100 %) et le **rollback** selon une analyse Prometheus ; sans maillage, il s'appuie sur le nombre de pods (la précision dépend des réplicas). Les deux se combinent : Argo Rollouts pilote les poids d'un `VirtualService` Istio.

### Installation de Linkerd et mTLS (Q263 et Q264)

- **Installation (Q263)** : Helm, charts `linkerd-edge/linkerd-crds` et `linkerd-edge/linkerd-control-plane` version 2026.12.3 ; manifests et valeurs dans `k8s/linkerd/`. Le plan de contrôle (`destination`, `identity`, `proxy-injector`) tourne dans le namespace `linkerd`.
- **Certificats** : la chaîne de confiance est gérée par **cert-manager** (déjà présent) : une autorité racine (1 an) et un certificat d'émetteur de **48 h renouvelé automatiquement**. Aucune clé n'est manipulée ni stockée dans Git.
- **Injection automatique** : le namespace de démonstration `mesh-demo` porte l'annotation `linkerd.io/inject: enabled` ; chaque pod (`web` et `client`) passe en **2/2** (l'application plus le proxy Linkerd) sans modifier les déploiements.
- **Preuve du mTLS (Q264)** : le proxy du client expose `tcp_open_total{direction="outbound",authority="web.mesh-demo.svc.cluster.local",tls="true",server_id="default.mesh-demo.serviceaccount.identity.linkerd.cluster.local"}` : la connexion est chiffrée et l'identité du serveur est vérifiée par son certificat. Linkerd active le mTLS **par défaut**, sans configuration par service (contrairement à Istio, où il faut un `PeerAuthentication`).
- Captures : ![Q263 Linkerd et injection](docs/captures/activite9/q263-linkerd-pods.png) ![Q264 mTLS tls=true](docs/captures/activite9/q264-mtls-tls-true.png)
- **Limites** : l'extension d'observabilité `viz` (tableau de bord, `tap`) n'est pas installée pour économiser la RAM ; la preuve passe par les compteurs du proxy. Le serveur `whoami` n'ayant pas d'outil de lecture des métriques, seule la vue côté client est montrée. L'installation a aussi demandé de redémarrer K3s, dont la mémoire (3,5 Go) et le swap saturés ralentissaient toute la VM.

## Section 52 : CI/CD avancée (Q266 à Q268)

### Jeton éphémère ou secret statique (Q266)
Un **secret statique** (clé d'accès cloud rangée dans les secrets GitHub) vit des mois, peut fuiter (journaux, copie, ancien employé) et donne les mêmes droits à tout appelant. Avec **OIDC / Workload Identity Federation**, GitHub Actions présente un jeton signé qui prouve « je suis ce dépôt, cette branche, ce workflow » ; le fournisseur cloud l'échange contre des identifiants **valables quelques minutes** et limités à un rôle. Un jeton volé devient presque inutile quand il expire, et on peut restreindre l'accès à une branche précise. Ce laboratoire n'a pas de fournisseur cloud réel (Floci est local), donc la **fédération vers un cloud** n'est pas mise en œuvre.

**OIDC est pourtant utilisé dans ce dépôt** : le workflow `.github/workflows/provenance.yml` donne à son job la permission `id-token: write` et appelle `actions/attest-build-provenance`. GitHub émet un jeton OIDC valable quelques minutes ; Sigstore l'échange contre un certificat éphémère lié à l'identité du workflow (dépôt, branche, fichier) et signe l'attestation de l'image `ghcr.io/.../devsecops-api`. Aucune clé de signature n'est stockée dans les secrets, donc rien à faire fuiter ni à renouveler. Les permissions suivent le moindre privilège : `contents: read` par défaut pour tout le workflow, élargi seulement pour ce job (`packages`, `id-token`, `attestations`).

### Runners éphémères dans Kubernetes avec ARC (Q267 et Q268)

- **Installation (Q267)** : Actions Runner Controller en mode *runner scale set* (charts officiels `gha-runner-scale-set-controller` et `gha-runner-scale-set`, version 0.15.1), valeurs dans `k8s/arc/`. Le contrôleur est dans le namespace `arc-systems`, les runners dans un namespace dédié `arc-runners`. Le groupe `k3s-runners` démarre à **0 runner** (`minRunners: 0`, `maxRunners: 1`) : un pod éphémère est créé pour chaque job puis supprimé.
- **Authentification** : jeton GitHub *fine-grained*, limité à ce seul dépôt (permission `Administration` en lecture/écriture, expiration 7 jours), saisi à la main dans un secret Kubernetes `arc-github-pat` : il n'est ni dans Git ni dans l'historique du terminal.
- **Moindre privilège** : le conteneur du runner est non-root (UID 1001), sans élévation de privilèges et sans capacités (`securityContext`). Un contrôle Semgrep du pipeline l'a d'ailleurs exigé.
- **Garde-fou** : le dépôt étant public, un runner auto-hébergé ne doit jamais exécuter le code d'une pull request d'un tiers. Le workflow `.github/workflows/arc-runner-test.yml` se lance donc **uniquement à la main** (`workflow_dispatch`), avec `permissions: contents: read`.
- **Preuve (Q268)** : le run « ARC runner test » est en succès (8 s) ; son journal montre `Nom du pod runner : k3s-runners-runner-jt52k`, utilisateur `runner`, `Dans Kubernetes : 10.43.0.1`. Le pod a été créé à la demande puis supprimé à la fin du job. Détail : `docs/resultats/q267-q268-arc.txt`.
- **Incident** : le premier téléchargement de l'image du runner (`ghcr.io/actions/actions-runner`, 450 Mo) a échoué plusieurs fois (`connection reset by peer`, réseau instable de la VM). L'image a été téléchargée en avance avec `crictl pull` dans une boucle de reprise ; le job en attente a alors été exécuté (d'où la durée totale de 1 h 34 min, dont 8 s d'exécution réelle).

**Capture Q268** :

![Q268 job exécuté dans un pod runner du K3s](docs/captures/activite9/q268-job-dans-k3s.png)


---

# Activité 10 : sections 53 à 62 (Q269 à Q311)

| Section | Questions | État |
|---|---|---|
| 53 GitLab CI/CD | 269-270 | ⚠️ pipeline écrit et comparaison faite, non exécuté sur un runner GitLab |
| 54 Flux CD | 271-273 | ✅ Portfolio déployé par Flux, dérive corrigée en 58 s |
| 55 Multi-cluster | 274-277 | ✅ ApplicationSet et Karmada sur deux clusters K3s |
| 56 Crossplane | 278-284 | ✅ `WebApplication` complète et bucket S3 dans Floci |
| 57 kro | 285-287 | ✅ même `WebApplication` composée par kro |
| 58 Platform Engineering | 288-294 | ✅ Backstage, catalogue, template (essai à blanc) et Golden Path |
| 59 DORA Metrics | 295-296 | ✅ fait |
| 60 FinOps | 297-301 | ✅ fait |
| 61 Chaos Engineering | 302-306 | ⚠️ expériences faites ; Tempo sans trace et pas de capture Grafana |
| 62 Gestion d'incident | 307-311 | ✅ fait |

## Section 53 : GitLab CI/CD (Q269 à Q270)

**Q269 : pipeline reproduit.** Le fichier `.gitlab-ci.yml` reproduit 5 jobs du pipeline GitHub Actions `ci.yml` : `tests-api`, `tests-frontend`, `secrets` (Gitleaks), `sast` (Semgrep) et `dependencies` (npm audit), répartis en deux étapes (`test` puis `security`). **Limite honnête** : le fichier a été écrit et sa syntaxe YAML vérifiée, mais il n'a pas été exécuté sur un runner GitLab (le dépôt est sur GitHub).

**Q270 : comparaison Jenkins, GitHub Actions et GitLab CI/CD.**

| Critère | Jenkins | GitHub Actions | GitLab CI/CD |
|---|---|---|---|
| Configuration | `Jenkinsfile` (Groovy) ou jobs configurés dans l'interface | Workflows YAML dans `.github/workflows/` | Un seul `.gitlab-ci.yml`, avec étapes (`stages`) et modèles (`include`) |
| Runners | Contrôleur et agents à installer et à maintenir soi-même | Runners hébergés par GitHub, ou auto-hébergés (ici ARC dans K3s) | GitLab Runner partagé ou auto-hébergé, exécuteurs Docker ou Kubernetes |
| Secrets | Magasin de credentials Jenkins (via plugins) | Secrets et variables GitHub, authentification OIDC vers les clouds | Variables CI/CD masquées et protégées, intégration possible avec Vault |
| Sécurité | Dépend beaucoup des plugins : grande surface d'attaque, mises à jour fréquentes | Actions tierces à épingler par SHA (fait ici), permissions minimales du `GITHUB_TOKEN` | Modèles de sécurité fournis (SAST, détection de secrets, dépendances) ; les fonctions avancées dépendent de l'offre |
| Maintenance | Élevée : serveur, Java, plugins, sauvegardes | Faible avec les runners hébergés ; moyenne en auto-hébergé | Faible en SaaS ; moyenne en auto-hébergé |
| Intégration Git | Par webhooks et plugins, indépendant de la forge | Native avec GitHub (PR, checks obligatoires, Dependabot) | Native avec GitLab (merge requests, registre, environnements) |

**Conclusion.** Jenkins est le plus flexible mais le plus coûteux à maintenir ; GitHub Actions est le plus simple quand le code est déjà sur GitHub (notre cas) ; GitLab CI/CD offre la plateforme la plus intégrée (code, CI, registre, sécurité) au sein d'un seul outil.


## Section 54 : Flux CD (Q271 à Q273)

**✅ Portfolio déployé par Flux** ([exécution du 01/01/2027](https://github.com/soulaymahableni/devsecops-portfolio-next/actions/runs/53179170630)). `lab/54-flux.sh` installe Flux 2.10.2 dans un cluster neuf et déploie le Portfolio depuis ce dépôt (`k8s/flux/portfolio.yaml`) : frontend, API et PostgreSQL démarrés, API en bonne santé. Dérive testée : API passée à la main de 1 à 3 replicas, remise à 1 par Flux en **58 s**, pour un intervalle d'une minute. Preuve : `docs/resultats/q271-q272-flux-portfolio.txt`.

**Premier essai sur la VM (TP20).** Flux 2.10.0 est installé dans le namespace `flux-system` (4 contrôleurs : source, kustomize, helm, notification ; `flux check` : « all checks passed »). Il suit le dépôt `tp20-flux` (installation faite lors d'un TP précédent, dépôt séparé de celui-ci) : une source Git (`k8s/flux/gitrepository.yaml`, interrogée chaque minute, accès par clé SSH) et une Kustomization `apps-dev` (`k8s/flux/kustomization-apps-dev.yaml`) qui applique le dossier `./apps/dev` avec `prune: true`. L'application `whoami` (namespace `whoami-flux`, 2 replicas) est déployée ainsi.

**Preuve GitOps : correction d'une dérive.** J'ai passé `whoami` de 2 à 4 replicas à la main, alors que Git en déclare 2. Flux a ramené le Deployment à 2 replicas : `docs/resultats/q272-flux-derive.txt`.

**Flux CD et Argo CD.**

| Critère | Flux CD | Argo CD (utilisé pour le portfolio) |
|---|---|---|
| Modèle | Ensemble de contrôleurs, chacun avec ses ressources (`GitRepository`, `Kustomization`, `HelmRelease`) | Un serveur avec la ressource `Application` (et `ApplicationSet`) |
| Interface | Pas d'interface web native, tout passe par `kubectl` et la CLI `flux` | Interface web très complète |
| Principe | Pull : le cluster lit Git | Pull : le cluster lit Git |
| Plusieurs environnements | Une Kustomization par environnement | `ApplicationSet` (dev, staging, prod dans ce projet) |

**Limites du premier essai sur la VM (TP20).**
- Flux n'avait pas été installé pendant cette séance : il existait déjà depuis le TP20 et suit un autre dépôt que celui du portfolio.
- Le test de dérive a été perturbé par la surcharge de la VM : les contrôleurs Flux ont été redémarrés par Kubernetes, et la correction a eu lieu après leur retour (entre 13:05 et 13:12 UTC). Le délai exact de correction n'a donc pas été mesuré. Avec un intervalle d'une minute et une VM saine, elle se produit en général en moins de deux minutes.
- Au début, `apps-dev` était en erreur car Kyverno n'avait plus de pod disponible (webhook sans endpoint) ; il est revenu `READY True` après une réconciliation forcée.


## Section 55 : Kubernetes multi-cluster (Q274 à Q277)

**✅ Réalisé** ([exécution du 01/01/2027](https://github.com/soulaymahableni/devsecops-portfolio-next/actions/runs/53179170630)). Script `lab/55-multicluster.sh`, résultats dans `docs/resultats/q274-q277-multicluster.txt`.

- **Q274 :** deux clusters K3s, `cluster-a` et `cluster-b`, créés avec k3d sur un runner GitHub de 16 Go (la VM de 10 Go ne peut pas les porter).
- **Q275-Q276 :** Argo CD, installé dans `cluster-a`, déploie le Portfolio sur les deux. L'ApplicationSet (`k8s/multicluster/applicationset.yaml`) crée une application pour chaque cluster portant l'étiquette `lab=multicluster` : ajouter un cluster ne demande aucun nouveau fichier.
- **Q277 :** Karmada répartit les replicas d'un seul Deployment entre les deux clusters (`k8s/multicluster/karmada-demo.yaml`), 4 en 2 + 2, puis 6 en 3 + 3.

**ApplicationSet et Karmada.**

| Critère | Argo CD ApplicationSet | Karmada |
|---|---|---|
| Rôle | Génère une application par cluster depuis Git | Orchestrateur : une API Kubernetes au-dessus des clusters |
| Répartition des replicas | Non : chaque cluster reçoit la définition complète | Oui : replicas divisés selon des poids ou les ressources |
| Panne d'un cluster | Les autres continuent, sans transfert de charge | Peut replanifier la charge ailleurs, si le basculement est activé |
| Source de vérité | Git | API de Karmada (combinable avec Argo CD) |
| Différences par cluster | Paramètres du générateur, overlays Kustomize | `OverridePolicy` |
| Composants à exploiter | Aucun de plus si Argo CD est déjà là | Un plan de contrôle complet (API server, etcd, ordonnanceur) |
| Quand le choisir | Même application sur plusieurs clusters, en GitOps | Placement dynamique et haute disponibilité entre clusters |

**Limites.** Les deux clusters tournent sur la même machine et n'existent que pendant le test : cela prouve le mécanisme, pas la résistance à la perte d'un site.


## Section 56 : Crossplane (Q278 à Q284)

**✅ Réalisé** ([exécution du 01/01/2027](https://github.com/soulaymahableni/devsecops-portfolio-next/actions/runs/53179170630)).

**Premier essai sur la VM (17/12/2026).** Crossplane 2.5.0 et le XRD étaient installés, mais le fournisseur AWS n'a jamais démarré sur la VM saturée (`docs/resultats/q279-q283-etat-crossplane.txt`), et l'API `WebApplication` n'avait ni `environment` ni base de données. Cette section a donc été refaite sur un runner GitHub de 16 Go avec `lab/56-crossplane.sh`.

- **Q278-Q279 :** installation par Helm et liste des CRD (`docs/resultats/q278-q283-crossplane.txt`).
- **Q280 :** le fournisseur AWS S3 communautaire vise Floci ; le bucket `portfolio-crossplane` est la première Managed Resource (`k8s/crossplane/bucket-floci.yaml`).
- **Q281 :** le XRD `WebApplication` accepte `frontend`, `api`, `environment` et `replicas`. Sa portée est `Cluster`, car une ressource de namespace ne peut pas créer un Namespace.
- **Q282-Q283 :** la Composition génère Namespace, ConfigMap, base PostgreSQL, Deployments, Services et Ingress. `function-sequencer` crée le Namespace en premier.

```yaml
apiVersion: platform.example.org/v1alpha1
kind: WebApplication
metadata:
  name: portfolio
spec:
  frontend: devsecops-portfolio:1.0
  api: devsecops-api:1.0
  environment: dev
  replicas: 1
```

Résultat de `kubectl get managed -A` :

```text
NAMESPACE   NAME                                              SYNCED   READY   EXTERNAL-NAME          AGE
default     bucket.s3.aws.m.upbound.io/portfolio-crossplane   True     True    portfolio-crossplane   24s
```

**Difficulté.** Le client S3 Control appelle `<numéro de compte>.<adresse>`, ce qui échouait avec l'IP de Floci. Un nom `floci.lab`, déclaré dans CoreDNS (`k8s/crossplane/dns-floci.yaml`), règle le problème.

**Limites.** La base utilise un volume `emptyDir` (données perdues avec le pod) et son mot de passe est créé par le script, jamais dans Git. Le S3 est émulé.

**Terraform et Crossplane.**

| Critère | Terraform | Crossplane |
|---|---|---|
| Exécution | Commande lancée à la demande (`plan`, `apply`) | Contrôleurs dans le cluster, en continu |
| État | Fichier d'état à stocker et à protéger | État dans l'API Kubernetes |
| Dérive | Détectée seulement au prochain `plan` | Corrigée automatiquement par la réconciliation |
| Langage | HCL | YAML Kubernetes (XRD, Composition) |
| Droits d'accès | Gérés autour de l'outil | RBAC Kubernetes, comme le reste du cluster |
| Usage en GitOps | Possible, avec un outil en plus | Naturel avec Argo CD ou Flux |


## Section 57 : kro, Kube Resource Orchestrator (Q285 à Q287)

**✅ Réalisé** ([exécution du 01/01/2027](https://github.com/soulaymahableni/devsecops-portfolio-next/actions/runs/53179170630)). Script `lab/57-kro.sh`, résultats dans `docs/resultats/q285-q286-kro.txt`. Un premier essai sur la VM avait accepté une définition (`Active`), mais le contrôleur redémarrait sans cesse par manque de ressources.

- **Q285 :** kro 0.11.0 est installé avec des droits minimaux (`rbac.mode=aggregation` et `k8s/kro/rbac.yaml`).
- **Q286 :** la ResourceGraphDefinition `k8s/kro/rgd-webapplication.yaml` crée le type `WebApplication`, avec les mêmes paramètres et les mêmes neuf ressources que la Composition Crossplane. kro déduit l'ordre de création des références entre ressources. Passer `replicas` de 1 à 2 dans l'instance a suffi pour mettre à jour l'API et le frontend.

**Q287 : comparaison.**

| Critère | Helm | Kustomize | Crossplane Compositions | kro |
|---|---|---|---|---|
| Principe | Modèles de texte et valeurs | Base et correctifs YAML | API de plateforme réconciliée en continu | API réconciliée, définie par un graphe de ressources |
| Où ça s'exécute | Sur le poste ou en CI | Sur le poste, `kubectl -k` ou GitOps | Contrôleur dans le cluster | Contrôleur dans le cluster |
| Nouvelle API Kubernetes | Non | Non | Oui (XRD) | Oui (CRD générée) |
| Correction des dérives | Non, sauf avec un outil GitOps | Non, sauf avec un outil GitOps | Oui | Oui |
| Ressources cloud | Non | Non | Oui, par ses fournisseurs | Seulement par d'autres contrôleurs (ACK, Crossplane) |
| Ordre de création | Hooks | Aucun | Fonction dédiée (`function-sequencer`) | Déduit des références |
| Fichiers pour `WebApplication` ici | Chart `helm/portfolio` | `kustomize/` | XRD, Composition et 2 fonctions | 1 ResourceGraphDefinition |
| Maturité | Standard du marché | Intégré à `kubectl` | Mature | Jeune : API encore `v1alpha1` |

**Conclusion.** Kustomize ou Helm suffisent pour déployer une application. kro convient pour offrir une API simple au-dessus de ressources Kubernetes. Crossplane se justifie quand il faut aussi gérer du cloud.


## Section 58 : Platform Engineering (Q288 à Q294)

**✅ Réalisé** ([exécution du 01/01/2027](https://github.com/soulaymahableni/devsecops-portfolio-next/actions/runs/53179170630)). Script `lab/58-backstage.sh`, résultats dans `docs/resultats/q288-q290-backstage.txt`.

- **Q288 :** Backstage 1.58 est installé avec `create-app` (Node 24 obligatoire).
- **Q289 :** le frontend, l'API, son contrat et la base sont dans `backstage/catalogue/catalog-info.yaml`.
- **Q290 :** le Software Template `backstage/template/template.yaml` génère dépôt Git, Dockerfile, CI, manifestes Kubernetes et supervision. Il est testé avec l'essai à blanc de Backstage : les fichiers sont générés, les tests et l'image du service aussi, mais le dépôt GitHub n'est pas réellement créé (il faudrait un jeton avec droit d'écriture).
- **Q291 :** le Golden Path est décrit dans `docs/golden-path.md`.
- **Q292 :** le laboratoire devient une petite Internal Developer Platform : Backstage est la porte d'entrée, `WebApplication` (kro ou Crossplane) l'API, et Argo CD ou Flux le moteur de déploiement.

**Q293 : architecture en trois couches.**

```mermaid
flowchart TB
  subgraph Applications
    F[Frontend Next.js] --> A[API Express] --> D[(PostgreSQL)]
  end
  subgraph Platform
    B[Backstage] --> W[WebApplication : kro, Crossplane]
    G[Argo CD, Flux] --> W
    S[Kyverno, Vault, Keycloak]
    O[Prometheus, Grafana, Loki, Tempo]
  end
  subgraph Infrastructure
    K[K3s] --- T[Terraform, Ansible] --- V[VM, Docker, Floci]
  end
  Platform -->|deploie et protege| Applications
  Infrastructure -->|heberge| Platform
```

**Q294 : outils du projet par couche.**

| Couche | Rôle | Outils |
|---|---|---|
| Applications | Ce que voit l'utilisateur | Frontend Next.js, API Express, PostgreSQL du Portfolio |
| Platform | Services partagés en libre-service | Backstage, Argo CD, Flux, Argo Rollouts, kro, Crossplane, GitHub Actions, Jenkins, Harbor, Kyverno, Vault, Keycloak, cert-manager, Linkerd, Prometheus, Grafana, Loki, Tempo, OpenCost, Velero, Chaos Mesh |
| Infrastructure | Calcul, réseau, stockage | VM Ubuntu, Docker, K3s, Vagrant, Terraform, OpenTofu, Ansible, Floci (AWS émulé) |

**Limites.** Backstage est lancé en mode développement, avec connexion invité, et n'est pas déployé en permanence.


## Section 59 : DORA Metrics (Q295 à Q296)

**Q295 : mesure.** Le script `dora/calcul.py` calcule les quatre métriques DORA à partir de l'historique Git réel du dépôt (Pull Requests fusionnées dans `main`, du 03/11/2026 au 16/12/2026). Résultat brut : `docs/resultats/q295-dora.json`.

| Métrique DORA | Valeur mesurée | Comment elle est calculée |
|---|---|---|
| Deployment Frequency | **5,7 par semaine** (35 PR fusionnées en 43 jours) | nombre de PR fusionnées dans `main` rapporté à la durée |
| Lead Time for Changes | **0,2 h en médiane** (11,8 h en moyenne) | du premier commit de la branche à la fusion de la PR |
| Change Failure Rate | **17,1 %** (6 PR correctives sur 35) | PR dont la branche ou un commit commence par `fix` ou `revert` |
| Mean Time to Recovery | **4,3 h en médiane (approximation)** | délai de livraison des PR correctives |

**Lecture.** La médiane très basse du délai de livraison montre que la plupart des changements sont petits et passent vite les 10 checks ; la moyenne plus haute vient de quelques PR longues (par exemple l'installation des runners ARC, dont le téléchargement d'image a pris plus d'une heure). Il y a eu des semaines sans fusion (W48 à W50), consacrées au défi freelance.

**Q296 : tableau de bord.** Le script génère `docs/dora/index.html` (quatre indicateurs, PR par semaine, dernières PR) : capture `docs/captures/activite10/q296-dora-dashboard.png`.

![Tableau de bord DORA](docs/captures/activite10/q296-dora-dashboard.png)

**Limites honnêtes.** (1) Une fusion dans `main` n'est pas un déploiement en production : le déploiement réel passe ensuite par la branche `gitops` et Argo CD. (2) Le Change Failure Rate repose sur les noms de branches et de commits, ce qui est une approximation. (3) Le MTTR est estimé ; la mesure réelle de l'incident de la section 62 est de 15 min 41 s (0,26 h), à comparer à cette approximation. (4) Projet à une seule personne : les chiffres décrivent ce laboratoire, pas une équipe.

## Section 60 : FinOps (Q297 à Q301)

**Q297 : demandé contre consommé.** Le script `finops/rapport.py` compare, pour chaque conteneur du cluster, le CPU et la RAM demandés (`requests`) avec ce que `kubectl top` mesure. Résultat complet : `docs/resultats/q297-requests-vs-usage.csv`.

| Mesure avant optimisation (76 conteneurs) | Demandé | Utilisé |
|---|---|---|
| CPU | 3 275 m | 309 m (9 % de la demande) |
| RAM | 5 196 Mi | 4 283 Mi (82 % de la demande) |
| Conteneurs sans aucune request | 33 | |

**Q298 : OpenCost.** OpenCost 1.121.5 est installé par Helm dans le namespace `opencost` (`k8s/opencost/values.yaml`), branché sur le Prometheus du cluster. Coûts par namespace sur 2 jours (script `finops/opencost.py`) : `monitoring` 0,041 USD, `portfolio-prod` 0,030, `tp24` 0,021, `portfolio-dev` 0,020, `portfolio` 0,018, total 0,204 USD, avec une efficacité CPU proche de 0 % presque partout. OpenCost est ensuite remis à zéro réplica (`kubectl scale`) pour alléger la VM : il se relance en remettant 1 réplica.

**Q299 : workloads surdimensionnés.** Les plus gros écarts : `tempo`, `loki` et les `pg` de `tp24` (256 Mi demandés pour 46 à 95 Mi utilisés), et surtout les composants du Portfolio : `postgres` (128 Mi pour 18 Mi), `frontend` (128 Mi pour 31 Mi) et `api`, tous avec 100 m de CPU demandés pour 1 à 7 m utilisés.

**Q300 : optimisation.** Le script `finops/optimiser.py` ne modifie que les `requests` (jamais les limites, donc aucun risque de crash mémoire), à la fois dans `kustomize/base` et dans la branche `gitops` déployée par Argo CD : frontend 100 m / 128 Mi vers 10 m / 64 Mi, postgres 100 m / 128 Mi vers 20 m / 64 Mi, api 100 m vers 20 m (RAM inchangée).

**Q301 : comparaison avant et après (workloads du Portfolio uniquement, 15 conteneurs).** Coût estimé sur les requests avec un tarif de référence de 0,031 USD par coeur-heure et 0,0042 USD par Gio-heure.

| | CPU demandé | RAM demandée | Coût mensuel estimé |
|---|---|---|---|
| Avant | 1 425 m | 1 856 Mi | 37,80 USD |
| Après | 505 m | 1 408 Mi | 15,64 USD |
| Variation | -65 % | -24 % | **-59 %** |

Détail par composant : frontend 500 m / 640 Mi vers 140 m / 384 Mi ; postgres 400 m / 512 Mi vers 160 m / 320 Mi ; api 525 m / 704 Mi vers 205 m / 704 Mi (`docs/resultats/q300-apres-optimisation.csv`).

**Limites honnêtes.** (1) Le coût est une estimation sur un tarif cloud de référence : le laboratoire tourne sur une VM sans facture réelle. (2) Sur l'ensemble du cluster, le CPU demandé passe de 3 275 m à 2 225 m, mais cette baisse mélange l'optimisation et la mise à zéro de démos des sections 48, 49, 51, 52 et 60 pour libérer de la mémoire : seul le tableau du Portfolio mesure l'effet de l'optimisation seule. (3) La mesure « après » a été prise juste après une forte instabilité de la VM (CPU saturé, K3s redémarré), donc la consommation relevée est plus haute que d'habitude. (4) Les 33 conteneurs sans aucune request restent à traiter : c'est une mauvaise pratique, car le scheduler ne peut pas les placer correctement.


## Section 61 : Chaos Engineering avec Chaos Mesh (Q302 à Q306)

**Installation (Q302).** Chaos Mesh est installé avec Helm dans le namespace `chaos-mesh`, avec `k8s/chaos-mesh/values.yaml` (runtime containerd de K3s, tableau de bord et serveur DNS désactivés pour économiser la mémoire). Pour éviter tout accident, seul le namespace `portfolio-dev` est autorisé (`chaos-mesh.org/inject=enabled`) : `portfolio-staging` et `portfolio-prod` sont protégés. Les trois expériences sont dans `k8s/chaos-mesh/experiences/`.

| Expérience | Fichier | Résultat mesuré (2026-12-17, UTC) |
|---|---|---|
| Q303 : tuer un pod de l'API (`pod-kill`) | `10-tuer-pod-api.yaml` | Pod supprimé à 12:09:15, remplaçant prêt vers 12:12:40 : environ 3 min 25 s d'interruption. L'alerte `PortfolioApiIndisponible` a sonné à 12:11. |
| Q304 : latence réseau de 500 ms (`NetworkChaos`) | `20-latence-api.yaml` | Temps de réponse de `/api/health` : 171 à 233 ms avant, 1149 à 1261 ms pendant (environ +1 s : 500 ms à l'aller et au retour), 234 à 271 ms après. |
| Q305 : indisponibilité de 2 minutes (`pod-failure`) | `30-indisponibilite-api.yaml` | API en erreur (ECONNREFUSED puis ECONNRESET) de 12:23:42 à 12:26:01 : environ 2 min 20 s, rétablissement automatique. |

**Vérification (Q306).** Prometheus a déclenché `PortfolioApiIndisponible` (12:11 à 12:12 et 12:25 à 12:26) et `PortfolioApiRedemarrages` (12:27 à 12:35). Loki a collecté les journaux du pod tué et de son remplaçant. Tempo n'a trouvé aucune trace lente, car l'API de `dev` n'envoie pas de traces : la latence a été mesurée par des requêtes directes. Résultats détaillés : `docs/resultats/q302-q306-chaos.txt`.

**Ce que l'on apprend.** Avec un seul replica en `dev`, tuer un pod coupe réellement le service : en production, il faut au moins 2 replicas (et un PodDisruptionBudget) pour absorber ce cas. L'alerte met environ 2 minutes à se déclencher (délai `for: 1m` plus le temps de collecte). Le retour à la normale est automatique, car Kubernetes recrée le pod.

**Limites (à dire honnêtement).**
- La VM étant surchargée, les webhooks de Chaos Mesh dépassaient le délai par défaut de 5 s : leur `timeoutSeconds` a été porté à 30 s directement dans le cluster (changement non versionné dans Git).
- Les expériences n'ont été lancées que sur `portfolio-dev`, jamais en staging ni en production.
- Pas de capture Grafana : les données ont été lues via les API de Prometheus, Loki et Tempo.

## Section 62 : Gestion d'incident (Q307 à Q311)

Exercice réel sur l'environnement `portfolio-dev`, avec les alertes, le runbook et le rollback GitOps du projet (détails : `docs/resultats/q307-q311-incident.txt`).

- **Q307 : panne volontaire.** Un commit sur la branche `gitops` remplace l'hôte de la base de données de l'API par une valeur inexistante : le nouveau pod plante au démarrage.
- **Q308 : détection.** Une alerte dédiée (`k8s/monitoring/alertes-portfolio-api.yaml`, avec lien vers le runbook) passe en `firing` 4 min 19 s après le commit (environ 3 minutes d'attente d'Argo CD + 1 minute de condition). Capture : `docs/captures/activite10/q308-alerte-firing.png`.

![Alertes dans Alertmanager](docs/captures/activite10/q308-alerte-firing.png)

- **Q309 : diagnostic.** Les cinq étapes du runbook `docs/runbooks/api-indisponible.md` donnent la cause exacte dans les journaux (`P1001: Can't reach database server at postgres-inexistant:5432`) et désignent le commit fautif (`docs/resultats/q309-diagnostic.txt`).
- **Q310 : rollback.** `git revert` du commit de promotion sur `gitops` ; Argo CD redéploie la configuration saine ; l'alerte repasse à `inactive` 2 min 49 s après le push du revert.
- **Q311 : post-mortem.** `docs/postmortems/2026-12-16-api-dev-hote-base-de-donnees.md` (incident, impact, cause, détection, résolution, actions préventives).

**Temps de rétablissement mesuré : 15 min 41 s** (0,26 h), à comparer à l'approximation de 4,3 h de la section 59. **Impact utilisateur nul** : la mise à jour progressive de Kubernetes a gardé l'ancien pod en service. **Limites honnêtes** : l'incident est provoqué, donc le temps de réaction inclut mes pauses entre commandes ; la détection dépend de l'intervalle d'interrogation d'Argo CD ; les actions préventives marquées « à faire » dans le post-mortem ne sont pas encore réalisées.

# Avancement général

| Partie | Questions | État |
|---|---|---|
| Activité 4 : Vagrant, API, PostgreSQL, tests, pipeline | 43-69 | ✅ fait |
| Activité 5 : GitHub Actions et sécurité GitHub | 70-78 | ✅ fait |
| Activité 6 : Git Workflow | 79-84 | ✅ fait |
| Section 19 : optimisation des images | 85-89 | ✅ fait |
| Section 20 : Harbor | 90-95 | ✅ fait |
| Section 21 : Software Supply Chain | 96-105 | ✅ fait |
| Section 22 : Floci (AWS local) | 106-117 | ✅ fait |
| Section 23 : Terraform, les bases | 118-123 | ✅ fait |
| Section 24 : Terraform avancé | 124-133 | ✅ fait |
| Section 25 : Terraform et Ansible | 134-135 | ✅ fait |
| Section 26 : K3s et premiers objets | 136-143 | ✅ fait |
| Section 27 : Ansible, Vagrant, reconstruction | 144-146 | ⚠️ fait sauf Q145 (VT-x indisponible) |
| Section 28 : ConfigMap, Secret, PVC, Ingress | 147-152 | ✅ fait |
| Section 29 : HTTPS avec cert-manager | 153-155 | ✅ fait |
| Section 30 : ressources, sondes, HPA | 156-160 | ✅ fait |
| Section 31 : RBAC, securityContext, PSS | 161-166 | ✅ fait |
| Section 32 : NetworkPolicies | 167-170 | ⚠️ fait sauf Q170 (Cilium, RAM insuffisante) |
| Section 33 : Kyverno et Gatekeeper | 171-177 | ✅ fait |
| Section 34 : Sealed Secrets, Vault, ESO | 178-184 | ✅ fait |
| Section 35 : Trivy Operator, Kubescape, Falco | 185-189 | ✅ fait |
| Section 36 : Helm | 190-195 | ✅ fait |
| Section 37 : Kustomize | 196-200 | ✅ fait (PROD généré, non déployé : RAM) |
| Section 38 : Harbor et contrôle avant déploiement | 201-204 | ✅ fait |
| Section 39 : Argo CD | 205-210 | ✅ fait |
| Section 40 : environnements GitOps | 211-215 | ✅ fait |
| Section 41 : CI/CD GitOps avec Jenkins | 216-218 | ✅ fait (pipeline non rejoué en entier) |
| Section 42 : Prometheus et Grafana | 219-225 | ✅ fait |
| Section 43 : OpenTelemetry et traces | 226-230 | ✅ fait |
| Section 44 : Loki et corrélation métriques, journaux, traces | 231-233 | ✅ fait |
| Section 45 : SLI, SLO, alertes et runbook | 234-237 | ✅ fait (sans Alertmanager) |
| Section 46 : OWASP ZAP et k6 | 238-242 | ✅ fait (ZAP : 11 alertes avant, 8 après, aucune de niveau élevé ; k6 : seuils respectés) |
| Section 47 : Progressive Delivery | 243-248 | ✅ Q243-Q248 faites ; Q248 : OpenFeature implémenté (flag `disponibilite-freelance`) |
| Section 48 : CloudNativePG | 249-252 | ✅ cluster installé et sauvegarde S3 (Floci) prouvée |
| Section 49 : Velero | 253-256 | ✅ sauvegarde, suppression et restauration prouvées |
| Section 50 : Keycloak | 257-261 | ✅ réalisé (testé sur la VM) |
| Section 51 : Service Mesh | 262-265 | ✅ Linkerd installé, mTLS prouvé, comparaisons rédigées |
| Section 52 : CI/CD avancée | 266-268 | ✅ OIDC (Q266) et runners ARC (Q267-Q268) prouvés |
| Sections 53 à 62 : activité 10 | 269-311 | ✅ fait, sauf exécution GitLab (Q269) et traces Tempo et capture Grafana (Q306) |
