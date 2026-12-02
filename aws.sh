function aws.certificate.setup() {
  local CERT_FILE=~/prisma2.cba.pem
  if [ -f "$CERT_FILE" ]; then
    read -p "Certificate file $CERT_FILE already exists. Do you want to overwrite it? (y/n): " choice
    if [[ "$choice" == "y" || "$choice" == "Y" ]]; then
      echo "Overwriting the certificate file..."
      security find-certificate -c prisma2.cba -p > "$CERT_FILE"
      echo "Certificate saved to $CERT_FILE"
    else
      echo "Skipping the certificate setup."
    fi
  else
    security find-certificate -c prisma2.cba -p > "$CERT_FILE"
    echo "Certificate saved to $CERT_FILE"
  fi
}

function aws.login() {
  local profiles profile_name aws_creds

  echo "FILTERED ~/.AWS/CONFIG CONTENT:"
  grep -E '^\s*\[profile |^[ ]*//' ~/.aws/config

  echo "------------------"
  echo ""
  profiles=$(sed -n 's/^\[profile \(.*\)\]/\1/p' ~/.aws/config)
  profiles="$profiles open_console"

  echo "SELECT AN AWS PROFILE:"
  select profile_name in $profiles; do
    if [ "$profile_name" == "open_console" ]; then
      open "https://cba-cns.awsapps.com/start"
      return
    elif [ -n "$profile_name" ]; then
      break
    else
      echo "Invalid selection. Please try again."
    fi
  done

  proxy.unset

  export AWS_PROFILE=$profile_name

  aws_creds=$(aws configure export-credentials)
  if [[ $? -ne 0 ]]; then
    aws sso login --profile $profile_name
  fi

  aws sts get-caller-identity
  echo "Success. You are logged in with profile $profile_name."
}

function aws.eks.update.kubeconfig() {
  local clusters cluster_name

  clusters=$(aws eks list-clusters --query "clusters" --output text)

  echo "Select an EKS cluster to update kubeconfig:"
  select cluster_name in $clusters; do
    if [ -n "$cluster_name" ]; then
      aws eks update-kubeconfig --name "$cluster_name"
      echo "Kubeconfig updated for cluster $cluster_name"
      break
    else
      echo "Invalid selection. Please try again."
    fi
  done
}

function aws.setup() {
  proxy.local
  unset AWS_ACCESS_KEY_ID
  unset AWS_SECRET_ACCESS_KEY
  unset AWS_SESSION_TOKEN
}

function aws.configure.sso() {
  proxy.local
  aws configure set sso_session CBA-CNS
  aws configure set sso_start_url https://cba-cns.awsapps.com/start
  aws configure set sso_region ap-southeast-2
  aws configure set sso_registration_scopes sso:account:access
  aws configure sso
}

function aws_test_sts_getcalleridentity() {
  echo "Testing Caller Identity - STARTED"
  aws sts get-caller-identity
  echo "Testing Caller Identity - FINISHED"
}

function aws_test_s3() {
  echo "Testing S3 - STARTED"
  aws s3 ls
  echo "Testing S3 - FINISHED"
}

aws.generate.alias() {
  [ "$((${#AWS_PROFILES[@]} % 5))" -eq 0 ] || { echo 'AWS_PROFILES must contain groups of five fields.' >&2; return 2; }
}
