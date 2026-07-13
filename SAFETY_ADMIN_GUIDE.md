# BBSNI Safety Administration

Check these Supabase tables regularly while the app is live.

## Reports

1. Open `content_reports` and filter `status` to `pending`.
2. Review the referenced `chat_messages` or `feed_posts` row using `content_id`.
3. Remove content that breaks the community rules.
4. Set the report status to `reviewed` or `dismissed`.
5. Disable or remove accounts that repeatedly post abusive content.

## Account deletion

Complete every pending request within seven days.

1. Open `account_deletion_requests` and filter `status` to `pending`.
2. Copy the `user_id`.
3. In Storage, remove that user's folder from `task-photos` and `feed-uploads`.
4. Open Authentication > Users, find the same user ID, and delete the user.

Deleting the Auth user cascades through the app tables that reference the account.
Delete Storage files first because database deletion does not remove stored files.
