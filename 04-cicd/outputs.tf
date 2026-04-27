output "pipeline_name"        { value = aws_codepipeline.main.name }
output "codecommit_clone_url" { value = aws_codecommit_repository.main.clone_url_http }
output "artifacts_bucket"     { value = aws_s3_bucket.artifacts.bucket }
output "sns_topic_arn"        { value = aws_sns_topic.pipeline_notifications.arn }
