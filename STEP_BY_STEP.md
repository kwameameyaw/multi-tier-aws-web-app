# Step-by-Step Guide: Deploying the Multi-AZ Three-Tier App

This walks through everything from an empty laptop to a running, load-balanced, Multi-AZ app, then shows how to prove the high availability actually works and how to tear it all down. Plan for about 45 minutes, most of it waiting on AWS.

## Step 1: Install the tools

Install the **AWS CLI v2** (https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) and **Terraform 1.5 or newer** (https://developer.hashicorp.com/terraform/install). On macOS with Homebrew that's `brew install awscli` and `brew tap hashicorp/tap && brew install hashicorp/tap/terraform`.

Confirm both work:

```bash
aws --version
terraform -version
```

Optional, for shelling into instances later: install the **Session Manager plugin** for the AWS CLI.

## Step 2: Set up AWS credentials

Don't use your root account. In the IAM console, create a user (or use IAM Identity Center) with permissions to manage VPC, EC2, ELB, Auto Scaling, RDS, IAM, Secrets Manager, and SSM. For a personal learning account, `AdministratorAccess` is the simplest option.

Create an access key for that user, then run:

```bash
aws configure
# AWS Access Key ID:     <your key>
# AWS Secret Access Key: <your secret>
# Default region name:   us-east-1
# Default output format: json

aws sts get-caller-identity   # should print your account and user ARN
```

## Step 3: Set a billing alarm (do this, seriously)

In the AWS Billing console, create a budget (for example, $20/month) with an email alert. This stack costs roughly $4 to $5 per day while it runs.

## Step 4: Get the code and configure it

```bash
git clone <your-repo-url>
cd aws-3tier-terraform
cp terraform.tfvars.example terraform.tfvars
```

Open `terraform.tfvars` and review the values. The defaults work as is. If you're on a tight budget, set `single_nat_gateway = true`.

## Step 5: Initialize Terraform

```bash
terraform init
```

This downloads the AWS provider and creates the `.terraform/` folder and `.terraform.lock.hcl`. Commit the lock file to Git; it pins provider versions for everyone.

## Step 6: Format and validate

```bash
terraform fmt -recursive
terraform validate
```

`validate` should print `Success! The configuration is valid.`

## Step 7: Review the plan

```bash
terraform plan -out tfplan
```

Read through it. You should see roughly 45 resources to add, including the VPC, 6 subnets, 2 NAT gateways, the ALB, the launch template, the ASG, and the RDS instance. Nothing should be changed or destroyed on a first run.

## Step 8: Apply

```bash
terraform apply tfplan
```

Expect 15 to 20 minutes. NAT gateways take a couple of minutes, and the Multi-AZ RDS instance takes the longest because AWS builds the primary and the standby. The ASG launches instances only after the database exists, since the bootstrap script needs the DB endpoint.

When it finishes, Terraform prints the outputs.

## Step 9: Open the app

```bash
terraform output app_url
```

Wait 2 to 3 minutes for the instances to boot and pass health checks, then open the URL. You should see the instance ID, its Availability Zone, "Connected to RDS MySQL," and a visit counter.

Check target health from the CLI if the page doesn't load yet:

```bash
TG_ARN=$(aws elbv2 describe-target-groups --names three-tier-dev-tg --query 'TargetGroups[0].TargetGroupArn' --output text)
aws elbv2 describe-target-health --target-group-arn $TG_ARN \
  --query 'TargetHealthDescriptions[].[Target.Id,TargetHealth.State]' --output table
```

## Step 10: Prove the load balancing works

```bash
URL=$(terraform output -raw app_url)
for i in $(seq 1 10); do curl -s $URL | grep -o 'us-[a-z]*-[0-9][a-z]' | head -1; done
```

You should see both AZs appear. Refresh the browser and watch the per-AZ visit counts climb.

## Step 11: Test instance self-healing

Terminate one instance and watch the ASG replace it:

```bash
ASG=$(terraform output -raw asg_name)
ID=$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $ASG \
  --query 'AutoScalingGroups[0].Instances[0].InstanceId' --output text)
aws ec2 terminate-instances --instance-ids $ID
```

Keep refreshing the site: it stays up, served by the remaining instance. Within a few minutes, a new instance launches and joins the target group.

## Step 12: Test database failover

```bash
aws rds reboot-db-instance --db-instance-identifier three-tier-dev-mysql --force-failover
```

RDS promotes the standby in the other AZ and repoints the DNS endpoint. Expect the page to show a DB error for roughly 1 to 2 minutes, then recover with all previous visits intact. Confirm the primary moved:

```bash
aws rds describe-db-instances --db-instance-identifier three-tier-dev-mysql \
  --query 'DBInstances[0].[AvailabilityZone,SecondaryAvailabilityZone]'
```

## Step 13: Look inside an instance (no SSH needed)

```bash
aws ssm start-session --target <instance-id>
sudo cat /var/log/user-data.log     # bootstrap output
sudo systemctl status httpd php-fpm
```

## Step 14: Take screenshots for your portfolio

Good ones to capture: the app page showing each AZ, the target group with two healthy targets, the ASG's activity history after you terminated an instance, the RDS console showing Multi-AZ "Yes," and the terminal output of `terraform apply`.

## Step 15: Destroy everything

```bash
terraform destroy
```

Type `yes`. It takes about 10 minutes. Afterwards, double-check the EC2, VPC, RDS, and Elastic IP consoles in your region to confirm nothing is left running, since leftover NAT gateways and Elastic IPs keep billing.

## Troubleshooting

| Symptom | Likely cause | What to do |
|---|---|---|
| 502/503 from the ALB | Instances still booting | Wait 3 minutes; check target health (Step 9) |
| Targets unhealthy for a long time | Bootstrap failed | SSM in and read `/var/log/user-data.log` |
| Page says "Credentials not loaded yet" | Secret fetch failed | Check the instance role has `GetSecretValue` on the secret ARN; re-run the `aws secretsmanager` command from the log |
| "DB error: Connection timed out" | Security group or failover in progress | Confirm the DB SG allows 3306 from the app SG; wait if a failover is running |
| `InvalidClientTokenId` on plan | Bad AWS credentials | Re-run `aws configure` and `aws sts get-caller-identity` |
| Name already exists errors | A previous deploy wasn't destroyed | Change `environment` in tfvars or clean up the old resources |
