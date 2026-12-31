const en = {
  choose: 'Choose photos',
  add: 'Add photos',
  count: n => n === 1 ? '1 page' : n + ' pages',
  page: n => 'Page ' + n,
  earlier: n => 'Move page ' + n + ' earlier',
  later: n => 'Move page ' + n + ' later',
  remove: n => 'Remove page ' + n,
  moved: (from, to) => 'Moved page ' + from + ' to position ' + to + '.',
  removed: n => 'Removed page ' + n + '.',
  preparing: (n, total) => 'Preparing photo ' + n + ' of ' + total + '…',
  ready: n => n === 1 ? 'Your PDF is ready. Download it or add another photo.' : 'Your PDF is ready. Use the arrows to change page order.',
  download: size => 'Download PDF · ' + size,
  resized: 'Page size updated.',
  cleared: 'Cleared all pages.',
  tooMany: 'Choose up to 12 photos in total.',
  unsupported: 'Choose JPG, PNG, WebP or a supported HEIC or HEIF photo.',
  fileSize: 'Choose nonempty photos up to 25 MB each.',
  dimensions: 'Choose a smaller photo, up to 80 megapixels.',
  unreadable: 'Try a JPG or PNG.',
  failed: (n, hint) => 'Photo ' + n + ' could not be opened. No new pages were added. ' + hint,
  pdfError: 'Couldn’t create the PDF. Try removing a page or using smaller photos.',
  sampleError: 'Couldn’t prepare the sample. Choose a photo on this device instead.',
  studio: 'WILLOW   /   CERAMICS',
  samples: [
    ['Checklist.jpg', 'Market checklist', ['Canvas canopy', 'Oak display stands', 'Two folding tables', 'Card reader and cable', 'Paper bags and labels']],
    ['Inventory.jpg', 'Studio inventory', ['48 speckled mugs', '35 small plates', '32 espresso cups', '20 oatmeal bowls', '18 pitchers']]
  ]
}

const zhHans = {
  choose: '选择照片',
  add: '继续添加照片',
  count: n => '共 ' + n + ' 页',
  page: n => '第 ' + n + ' 页',
  earlier: n => '将第 ' + n + ' 页前移',
  later: n => '将第 ' + n + ' 页后移',
  remove: n => '移除第 ' + n + ' 页',
  moved: (from, to) => '已将第 ' + from + ' 页移至第 ' + to + ' 页。',
  removed: n => '已移除第 ' + n + ' 页。',
  preparing: (n, total) => '正在处理第 ' + n + ' 张照片，共 ' + total + ' 张…',
  ready: n => n === 1 ? 'PDF 已生成。可以下载文件，也可以继续添加照片。' : 'PDF 已生成。可用箭头调整顺序，再下载文件。',
  download: size => '下载 PDF · ' + size,
  resized: '已更新页面尺寸。',
  cleared: '已清空所有页面。',
  tooMany: '一份 PDF 最多可放 12 张照片。请少选几张，或先移除部分页面。',
  unsupported: '请选择 JPG、PNG、WebP，或当前浏览器支持的 HEIC、HEIF 照片。',
  fileSize: '请选择内容不为空且每张不超过 25 MB 的照片。',
  dimensions: '请换一张分辨率较低的照片，最多支持 8000 万像素。',
  unreadable: '请换用 JPG 或 PNG 格式的照片。',
  failed: (n, hint) => '第 ' + n + ' 张照片无法打开，本次未添加任何页面。' + hint,
  pdfError: '无法生成 PDF。请移除部分页面，或换用较小的照片。',
  sampleError: '暂时无法生成示例。你可以重试，或选择本机照片。',
  studio: '柳叶工作室   /   春日陶器系列',
  samples: [
    ['市集日程.jpg', '周六市集日程', ['08:30   布置摊位', '09:15   摆放陶器', '10:00   市集开幕', '13:00   补充货品', '16:00   收摊装车']],
    ['库存清单.jpg', '咖啡杯系列库存清单', ['48   白釉马克杯', '35   斑点釉小杯', '32   意式浓缩杯', '20   拿铁杯', '18   青瓷杯']]
  ]
}

export function photoCopy(language) {
  return language === 'zh-Hans' ? zhHans : en
}
