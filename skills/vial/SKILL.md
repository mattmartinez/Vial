---
name: vial
description: Work with Docker and Kubernetes in a copy of a Vial machine, so that the user's own containers and databases stay as they are. Use when the computer has the vial command and a task runs docker, docker compose, or kubectl, changes a database, needs services that may break, or runs beside other agents.
---

# Work in a copy of a Vial machine

Vial runs Docker in Linux machines on this computer. `vial fork` copies a machine with its images, containers, volumes, and databases, even while it runs. Do your work in a copy, and leave the user's machines alone.

## Make a copy

1. Find the machine that the project uses. `vial list` shows all machines. If `docker context show` answers `vial-dev`, the project most likely uses `dev`. Otherwise, look for its containers with `vial docker --profile NAME ps -a`. If no machine has them, the project does not run in Vial, and this skill does not apply.
2. Copy the machine. Name the copy after your task, and share the directory that you work in. On ext4, Vial copies the whole disk, so give the command several minutes.

		vial fork dev agent-1 --mount "$PWD"

3. Send every command to the copy. The second form suits test suites and other tools that look for Docker themselves.

		vial docker --profile agent-1 ps
		DOCKER_HOST="$(vial socket agent-1)" docker compose -p PROJECT ps
		vial kubectl --profile agent-1 get pods

The copy gets as much memory and as many processor cores as its source. For a smaller one, pass `--memory 4 --cpu 2` to `vial fork`. If you need none of the user's data, `vial start agent-1 --mount "$PWD"` makes an empty machine instead.

## Check where you connect

`localhost` still leads to the user's machine. A port that the source publishes stays with the source, so `localhost:5432` is the user's database and not yours. Check the address before you run a migration, a test suite, or anything else that writes.

- Run the client inside the copy, with `vial docker --profile agent-1 exec` or in a container on the same network.
- Open web pages by name, such as `http://web.agent-1.localhost:8425` for the container or the Compose service `web`. This works although the port stays with the source. `vial status agent-1` lists the addresses.
- To connect to anything else from the computer, publish the service in the copy under a port that the source does not use. For a Compose project, add the port in a second file.

		services:
		  db:
		    ports: ["127.0.0.1:15432:5432"]

		DOCKER_HOST="$(vial socket agent-1)" docker compose -p PROJECT -f compose.yaml -f agent-1.yaml up -d db

`vial status agent-1` lists the ports that stay with the source.

## Know what else differs

- The copy starts as if its power had failed. A database repairs itself first, so wait until it answers.
- The copy runs the same containers with the same passwords. Stop those that act outside the machine at once, such as a worker that sends mail.
- Containers that use a directory you did not share stay off. `vial fork` prints their names.
- Compose names a project after its directory. In another directory, such as a Git worktree, pass the source's project name with `-p`. `docker compose ls` shows it.
- If the copy is off when you come back, run `vial start agent-1`. Then start the containers that have no restart policy.

## Clean up

Save what the user needs, then delete the copy.

	vial docker --profile agent-1 cp CONTAINER:/path/to/result .
	vial delete agent-1 --force

- Delete only machines that you made for this task.
- Do not stop, restart, resize, or delete any other machine without asking the user.
- Do not run `vial use`. It changes where the user's own `docker` commands go.
